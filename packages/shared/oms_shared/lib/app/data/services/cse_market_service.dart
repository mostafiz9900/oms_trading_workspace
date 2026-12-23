import 'dart:async';
import 'dart:convert';

import 'package:broker_config/broker_config.dart';
import 'package:getxify/getxify.dart';

import '../../core/utils/helpers/log_helper.dart';
import '../../core/values/app_config.dart';
import '../../modules/home/controllers/home_controller.dart';
import '../../modules/portfolio/controllers/position_controller.dart';
import '../../modules/watchlist/data/fav_target_alert_service.dart';
import '../models/marquee_holder.dart';
import '../models/response/market_depth_model.dart';
import '../models/response/market_model.dart';
import '../models/market_identifier.dart';
import '../models/response/market_tick_message.dart';
import '../models/response/news_model.dart';
import '../models/response/time_sales_model.dart';
import '../models/response/sector_data_model.dart';
import 'exchange_service.dart';
import 'market_feed_view.dart';
import 'market_sector_summary_aggregator.dart';
import 'market_snapshot_analytics.dart';
import 'market_tick_store.dart';
import 'socket_db_service.dart';

/// CSE market feed of a house on both exchanges, kept apart from the DSE
/// feed: its own socket, tick store and list. The DSE socket and lists
/// (HomeController) are never touched by it.
///
/// Connects while CSE is selected and closes (dropping its quotes) when DSE
/// is selected again, so on DSE only the DSE socket is open, as before.
/// Single-exchange houses never start it.
class CseMarketService extends GetxService implements MarketFeedView {
  /// A house on both exchanges with CSE selected: screens show this feed.
  /// False while the service is not registered (nothing to show).
  static bool get isShown => isShownFor(ExchangeScope.quoteTrade);

  static bool isShownFor(ExchangeScope scope) =>
      Get.isRegistered<CseMarketService>() &&
      AppConfig.hasBothExchanges &&
      ExchangeService.currentFor(scope) == StockExchange.cse;

  /// Latest CSE quote of every order book, refreshed at most every
  /// [flushInterval].
  @override
  final RxList<MarketModel> quotes = <MarketModel>[].obs;

  static const flushInterval = Duration(milliseconds: 500);
  static const int maxTimeSalesEntries = 2500;

  /// Charts and sector figures are recomputed at most this often (as for
  /// DSE in HomeController).
  static const analyticsInterval = Duration(seconds: 2);

  @override
  final RxString session = ''.obs;
  @override
  List<MarqueeHolder> marqueeList = [];
  @override
  List<Map<String, dynamic>> chartData = [];
  @override
  List<Map<String, dynamic>> chartDataShareType = [];
  @override
  List<SectorDataModel> sectorSummaryList = [];
  @override
  List<int> distributionCounts = [];
  @override
  int distributionTotal = 0;
  @override
  int distributionMaxCount = 0;

  /// Depth of the CSE stock selected on Quote, from the CSE depth socket
  /// (same message format as DSE: `{"<ob>": {"buy": [...], "sell": [...]}}`).
  @override
  List<MarketDepthModel> buys = [];
  @override
  List<MarketDepthModel> sells = [];

  /// Order book whose depth is subscribed (re-sent when the socket connects).
  MarketIdentifier? _depthOrderBook;

  /// Time & sales and news of the CSE stock selected on Quote, from the CSE
  /// time & sales socket (same messages as DSE: `tp` tsm / tsb / news_hist).
  @override
  final List<TimeAndSalesModel> timeAndSales = [];
  @override
  final List<TimeAndSalesModel> timeAndSalesHistory = [];
  @override
  final List<NewsModel> newsSingleItem = [];

  /// Subscriptions sent (re-sent when the socket connects), by `tp`.
  final Map<String, String> _timeSalesSubscriptions = {};
  Timer? _timeSalesRedraw;

  /// `OMS_CSE_SOCKET_MARKET_DEPTH_URL` is set (it may be the DSE URL, like
  /// the other CSE keys, until the CSE feed exists); else no CSE depth.
  static bool get hasDepthFeed => AppConfig.hasCseDepthFeed;

  final MarketSnapshotAnalytics _analytics = MarketSnapshotAnalytics();
  final MarketSectorSummaryAggregator _sectors =
      MarketSectorSummaryAggregator();
  DateTime? _lastAnalytics;

  final MarketTickStore _store = MarketTickStore();

  /// Latest raw CSE tick-store quotes (available immediately before the 500ms
  /// UI flush, used when re-selecting the matching listing after DSE -> CSE).
  Iterable<MarketModel> get storeQuotes => _store.quotes;
  Timer? _pendingFlush;
  final List<Worker> _exchangeWorkers = [];
  bool _open = false;
  bool _detailsOpen = false;
  bool _marketAnalyticsDirty = false;

  bool get isOpen => _open;

  @override
  void onInit() {
    super.onInit();
    if (!AppConfig.hasBothExchanges || !Get.isRegistered<ExchangeService>()) {
      return;
    }
    final exchange = Get.find<ExchangeService>();
    for (final selection in exchange.selections) {
      _exchangeWorkers.add(ever(selection, (_) => _syncConnection(exchange)));
    }
    _syncConnection(exchange);
  }

  void _syncConnection(ExchangeService exchange) {
    if (exchange.cseIsSelectedByAnyScope) {
      _connect();
      if (exchange.exchangeFor(ExchangeScope.market) == StockExchange.cse) {
        refreshMarketAnalyticsIfNeeded();
      }
    } else {
      _close();
    }
    if (exchange.exchangeFor(ExchangeScope.quoteTrade) == StockExchange.cse) {
      _connectDetails();
    } else {
      _closeDetails();
    }
  }

  void _connect() {
    if (_open) return;
    _open = true;
    var urlCse = AppConfig.marketUrlFor(StockExchange.cse);
    printLog('Connecting to CSE market socket: $urlCse');
    WebSocketService.instance.connect(
      socketId: AppConfig.cseMarketSocketId,
      url: urlCse,
      onMessage: onMessage,
      onConnected: () => printLog('✅ CSE market socket connected'),
      onError: (error) => printLog('⚠️ CSE market socket error: $error'),
    );
  }

  /// Opens depth and time-sales sockets only for the shared Quote/Trade scope.
  void _connectDetails() {
    if (_detailsOpen) return;
    _detailsOpen = true;
    if (hasDepthFeed) {
      WebSocketService.instance.connect(
        socketId: AppConfig.cseMarketDepthSocketId,
        url: AppConfig.marketDepthUrlFor(StockExchange.cse),
        onMessage: onDepthMessage,
        onConnected: () {
          printLog('✅ CSE market depth socket connected');
          final orderBook = _depthOrderBook;
          if (orderBook != null) _sendDepth('subscribe', orderBook);
        },
        onError: (error) => printLog('⚠️ CSE depth socket error: $error'),
      );
    }
    if (AppConfig.hasCseTimeSalesFeed) {
      WebSocketService.instance.connect(
        socketId: AppConfig.cseNewsTimeSalesSocketId,
        url: AppConfig.newsAndTimeAndSalesUrlFor(StockExchange.cse),
        onMessage: onTimeSalesMessage,
        onConnected: () {
          printLog('✅ CSE time & sales socket connected');
          _timeSalesSubscriptions.values.forEach(_sendTimeSales);
        },
        onError: (error) => printLog('⚠️ CSE time & sales error: $error'),
      );
    }
  }

  /// Opens the CSE feed briefly when needed and waits for the selected
  /// instrument to appear in the initial stream. On failure, closes the
  /// temporary connection so a rejected exchange switch leaves DSE running
  /// exactly as before.
  Future<bool> hasQuoteForSwitch(
    bool Function(MarketModel quote) matches, {
    Duration timeout = const Duration(seconds: 8),
    Duration initialFeedWindow = const Duration(seconds: 3),
  }) async {
    if (_store.quotes.any(matches)) return true;

    final wasOpen = _open;
    _connect();
    final result = Completer<bool>();
    Timer? noMatchTimer;
    final timeoutTimer = Timer(timeout, () {
      if (!result.isCompleted) result.complete(false);
    });

    void inspect(List<MarketModel> rows) {
      if (rows.any(matches)) {
        if (!result.isCompleted) result.complete(true);
        return;
      }
      if (rows.isNotEmpty) {
        noMatchTimer ??= Timer(initialFeedWindow, () {
          if (!result.isCompleted) result.complete(false);
        });
      }
    }

    final subscription = quotes.listen(inspect);
    inspect(quotes.toList());
    final found = await result.future;
    await subscription.cancel();
    timeoutTimer.cancel();
    noMatchTimer?.cancel();

    final cseStillSelected =
        Get.isRegistered<ExchangeService>() &&
        Get.find<ExchangeService>().cseIsSelectedByAnyScope;
    if (!found && !wasOpen && !cseStillSelected) _close();
    return found;
  }

  /// Subscribes [tp] (`tsm`, `tsb`, `news_hist`) of [orderBook], as
  /// HomeController.subscribeTimeAndSales does on the DSE socket.
  void subscribeTimeSales(String tp, String tid, String orderBook) {
    final body = jsonEncode({
      'ac': 'subscribe',
      'tp': tp,
      'tid': int.parse(tid),
      'ob': marketIdentifierFromJson(orderBook),
    });
    _timeSalesSubscriptions[tp] = body;
    _sendTimeSales(body);
  }

  void _sendTimeSales(String body) {
    if (!_detailsOpen || !AppConfig.hasCseTimeSalesFeed) return;
    WebSocketService.instance.sendMessage(
      AppConfig.cseNewsTimeSalesSocketId,
      body,
    );
  }

  /// One message of the CSE time & sales socket; same handling as DSE
  /// (TimeSalesMixin) for the stock's lists.
  void onTimeSalesMessage(String message) {
    final Object? decoded;
    try {
      decoded = jsonDecode(message);
    } on FormatException catch (e) {
      printLog('CSE time & sales message skipped: $e');
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    final data = decoded['d'];
    try {
      switch (decoded['tp']) {
        case 'tsm':
          if (data is List) {
            final parsed = timeAndSalesModelFromMap(data);
            timeAndSales
              ..clear()
              ..addAll(
                parsed.length > maxTimeSalesEntries
                    ? parsed.sublist(0, maxTimeSalesEntries)
                    : parsed,
              );
            _redraw(['timeAndSales'], now: true);
          } else if (data is Map<String, dynamic>) {
            timeAndSales.insert(0, TimeAndSalesModel.fromMap(data));
            if (timeAndSales.length > maxTimeSalesEntries) {
              timeAndSales.removeRange(
                maxTimeSalesEntries,
                timeAndSales.length,
              );
            }
            _redraw(['timeAndSales'], now: false);
          } else {
            _redraw(['timeAndSales'], now: true);
          }
        case 'tsb':
          if (data is List) {
            final parsed = data
                .map((e) => TimeAndSalesModel.fromMap(e))
                .toList();
            timeAndSalesHistory
              ..clear()
              ..addAll(
                parsed.length > maxTimeSalesEntries
                    ? parsed.sublist(0, maxTimeSalesEntries)
                    : parsed,
              );
          } else if (data is Map<String, dynamic>) {
            timeAndSalesHistory.insert(0, TimeAndSalesModel.fromMap(data));
            if (timeAndSalesHistory.length > maxTimeSalesEntries) {
              timeAndSalesHistory.removeRange(
                maxTimeSalesEntries,
                timeAndSalesHistory.length,
              );
            }
          } else {
            timeAndSalesHistory.clear();
          }
          _redraw(['timeAndSalesHistory'], now: true);
        case 'news_hist':
          if (data is List) {
            newsSingleItem
              ..clear()
              ..addAll(newsModelFromMap(data));
          } else if (data is Map<String, dynamic>) {
            newsSingleItem.insert(0, NewsModel.fromMap(data));
          } else {
            newsSingleItem.clear();
          }
          _redraw(['newsSingleItem'], now: true);
      }
    } catch (e) {
      printLog('❌ CSE time & sales parse error: $e');
    }
  }

  /// Redraws the Quote builders while CSE is shown; single trades at most
  /// every 500 ms (as DSE throttles them).
  void _redraw(List<String> ids, {required bool now}) {
    if (!isShown || !Get.isRegistered<HomeController>()) return;
    if (now) {
      _timeSalesRedraw?.cancel();
      _timeSalesRedraw = null;
      Get.find<HomeController>().update(ids);
      return;
    }
    _timeSalesRedraw ??= Timer(flushInterval, () {
      _timeSalesRedraw = null;
      if (isShown && Get.isRegistered<HomeController>()) {
        Get.find<HomeController>().update(ids);
      }
    });
  }

  /// Subscribes [orderBook]'s depth (unsubscribing the previous one) or, with
  /// `unsubscribe`, stops it.
  void sendDepth(String type, MarketIdentifier orderBook) {
    if (type == 'subscribe') {
      if (_depthOrderBook != orderBook) {
        buys = [];
        sells = [];
      }
      _depthOrderBook = orderBook;
    } else if (_depthOrderBook == orderBook) {
      _depthOrderBook = null;
    }
    _sendDepth(type, orderBook);
  }

  void _sendDepth(String type, MarketIdentifier orderBook) {
    if (!_detailsOpen || !hasDepthFeed) return;
    WebSocketService.instance.sendMessage(
      AppConfig.cseMarketDepthSocketId,
      jsonEncode({'type': type, 'ob': orderBook}),
    );
  }

  /// One message of the CSE depth socket.
  void onDepthMessage(String message) {
    final Object? decoded;
    try {
      decoded = jsonDecode(message);
    } on FormatException catch (e) {
      printLog('CSE depth message skipped: $e');
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    if (decoded.containsKey('message') || decoded['type'] == 'heartbeat') {
      return;
    }
    var changed = false;
    decoded.forEach((key, value) {
      if (value is! Map<String, dynamic>) return;
      // Only the subscribed stock (an older one may still be in flight).
      if (_depthOrderBook != null && key != '$_depthOrderBook') return;
      try {
        final depth = MarketDepthData.fromJson(value);
        buys = depth.buy;
        sells = depth.sell;
        changed = true;
      } catch (e) {
        printLog('CSE depth parse error for $key: $e');
      }
    });
    if (changed && isShown && Get.isRegistered<HomeController>()) {
      Get.find<HomeController>().refreshMarketDepth();
    }
  }

  /// Closed for the app's background / logout (see [suspend]).
  bool _suspended = false;

  bool get isSuspended => _suspended;

  /// App paused or HomeController closed: closes the CSE sockets as
  /// HomeController closes the DSE ones (battery). Quotes and depth are kept,
  /// as the DSE lists are; [resume] connects again.
  void suspend() {
    if (!_open && !_detailsOpen) return;
    _open = false;
    _suspended = true;
    _pendingFlush?.cancel();
    _pendingFlush = null;
    _disconnect(AppConfig.cseMarketSocketId);
    _closeDetails(clearData: false);
  }

  /// App resumed / HomeController connected again: reconnects if CSE is still
  /// selected (the depth stock is re-subscribed on connect).
  void resume() {
    if (!_suspended) return;
    _suspended = false;
    final exchange = Get.isRegistered<ExchangeService>()
        ? Get.find<ExchangeService>()
        : null;
    if (exchange?.cseIsSelectedByAnyScope == true) _connect();
    if (exchange?.exchangeFor(ExchangeScope.quoteTrade) == StockExchange.cse) {
      _connectDetails();
    }
  }

  void _close() {
    if (!_open && !_detailsOpen && !_suspended) return;
    _open = false;
    _suspended = false;
    _disconnect(AppConfig.cseMarketSocketId);
    _closeDetails();
    _pendingFlush?.cancel();
    _pendingFlush = null;
    _store.clear();
    quotes.clear();
    session.value = '';
    marqueeList = [];
    chartData = [];
    chartDataShareType = [];
    sectorSummaryList = [];
    distributionCounts = [];
    distributionTotal = 0;
    distributionMaxCount = 0;
    _lastAnalytics = null;
  }

  void _closeDetails({bool clearData = true}) {
    final wasOpen = _detailsOpen;
    _detailsOpen = false;
    if (wasOpen) {
      _disconnect(AppConfig.cseMarketDepthSocketId);
      _disconnect(AppConfig.cseNewsTimeSalesSocketId);
    }
    _timeSalesRedraw?.cancel();
    _timeSalesRedraw = null;
    if (!clearData) return;
    _timeSalesSubscriptions.clear();
    timeAndSales.clear();
    timeAndSalesHistory.clear();
    newsSingleItem.clear();
    _depthOrderBook = null;
    buys = [];
    sells = [];
  }

  /// Pull-to-refresh: drop the quotes and connect again.
  void reconnect() {
    if (!_open) return;
    _close();
    final exchange = Get.isRegistered<ExchangeService>()
        ? Get.find<ExchangeService>()
        : null;
    if (exchange?.cseIsSelectedByAnyScope == true) {
      _syncConnection(exchange!);
    }
  }

  /// One message of the CSE market socket (same format as the DSE feed).
  void onMessage(String message) {
    final MarketTickMessage event;
    try {
      event = MarketTickMessage.decode(message);
    } on Exception catch (e) {
      printLog('CSE market message skipped: $e');
      return;
    }
    if (event.kind == MarketTickKind.session) {
      session.value = '${event.payload['cs']}';
      return;
    }
    if (event.kind != MarketTickKind.quote) return;
    if (_store.apply(normalizeCseTick(event.payload)) == null) return;
    _pendingFlush ??= Timer(flushInterval, _flush);
  }

  /// CSE tick → the values the DSE feed uses, so the same screens and
  /// calculations work (only the CSE feed is changed):
  /// - instrument type `EQUITY` / `Mutual Fund` → `EQ` / `MF`;
  /// - `c` (close) comes equal to the reference price, so change and
  ///   gainer / loser read 0; the last traded price `lp` is used as close
  ///   once there is one, and a tick without `lp` keeps the close it has.
  static Map<String, dynamic> normalizeCseTick(Map<String, dynamic> tick) {
    final type = tick['it'];
    if (type is String) {
      tick['it'] = _cseInstrumentTypes[type] ?? type;
    }
    final last = tick['lp'];
    if (last is num && last > 0) {
      tick['c'] = last;
    } else if (!tick.containsKey('lp')) {
      tick.remove('c');
    }
    return tick;
  }

  static const _cseInstrumentTypes = {'EQUITY': 'EQ', 'Mutual Fund': 'MF'};

  /// Recomputes deferred CSE Market tab marquee/charts when the user switches
  /// back to the Market tab or flips the Market scope to CSE.
  void refreshMarketAnalyticsIfNeeded() {
    if (!_open || quotes.isEmpty) return;
    if (!_marketAnalyticsDirty && marqueeList.isNotEmpty) return;
    _marketAnalyticsDirty = false;
    marqueeList = _marquee(quotes);
    _computeAnalytics();
    _lastAnalytics = DateTime.now();
    if (Get.isRegistered<HomeController>()) {
      Get.find<HomeController>().update([
        'marquee',
        'marketListByGainer',
        'marketListByShareType',
        'sectorListUpdate',
        'sectorSummary',
        'distributionChartUpdate',
      ]);
    }
  }

  void _flush() {
    _pendingFlush = null;
    if (!_open) return;
    quotes.assignAll(_store.quotes);
    FavTargetAlertService.evaluateQuotes(quotes, exchange: 'CSE');
    final home = Get.isRegistered<HomeController>()
        ? Get.find<HomeController>()
        : null;
    final computeMarketAnalytics =
        home == null ||
        (isShownFor(ExchangeScope.market) && home.currentIndex == 0);
    var analytics = false;
    if (computeMarketAnalytics) {
      _marketAnalyticsDirty = false;
      marqueeList = _marquee(quotes);
      final now = DateTime.now();
      analytics =
          _lastAnalytics == null ||
          now.difference(_lastAnalytics!) >= analyticsInterval;
      if (analytics) {
        _lastAnalytics = now;
        _computeAnalytics();
      }
    } else {
      _marketAnalyticsDirty = true;
    }
    _redrawMarketScreens(analytics: analytics);
  }

  /// PUBLIC stocks, sorted by short name (as the DSE marquee).
  static List<MarqueeHolder> _marquee(List<MarketModel> all) => [
    for (final m in all)
      if (m.group == 'PUBLIC')
        MarqueeHolder(
          status: m.status,
          shortName: m.shortName,
          chg: m.chg,
          last: m.last,
          d: m.d,
        ),
  ]..sort((a, b) => (a.shortName ?? '').compareTo(b.shortName ?? ''));

  void _computeAnalytics() {
    chartData = _analytics.calculateSectorGainers(quotes);
    chartDataShareType = _analytics.calculateSectorShareTypeValues(quotes);
    sectorSummaryList = _sectors.generate(quotes);
    final buckets = Get.isRegistered<HomeController>()
        ? Get.find<HomeController>().buckets
        : const <Bucket>[];
    final summary = _analytics.calculateMovementDistribution(quotes, buckets);
    if (summary != null) {
      distributionCounts = summary.counts;
      distributionTotal = summary.total;
      distributionMaxCount = summary.maxCount;
    }
  }

  /// The market screens are GetBuilders of HomeController; redraw them while
  /// they show this feed.
  void _redrawMarketScreens({required bool analytics}) {
    if (!Get.isRegistered<HomeController>()) return;
    final home = Get.find<HomeController>();
    var selectedUpdated = false;
    if (isShown) {
      home.onShownFeedFlushed();
      final selectedOrderBook = home.marketData.orderBook;
      if (selectedOrderBook != null) {
        final latest = _store.quoteFor(selectedOrderBook);
        if (latest != null && !identical(latest, home.marketData)) {
          home.marketData = latest;
          selectedUpdated = true;
        }
      }
    }
    if (isShownFor(ExchangeScope.favorites)) home.onFavoritesFeedFlushed();
    if (isShownFor(ExchangeScope.portfolio) &&
        Get.isRegistered<PositionController>()) {
      Get.find<PositionController>().update();
    }
    if (isShownFor(ExchangeScope.search)) home.onSearchFeedFlushed();
    final marketOnCse = isShownFor(ExchangeScope.market);
    final detailsOnCse = isShown && home.currentIndex == 1;
    if (marketOnCse || selectedUpdated || detailsOnCse) {
      home.update([
        'marketList',
        if (selectedUpdated) 'trade_ticker_data',
        if (marketOnCse) ...[
          'marquee',
          if (analytics) ...[
            'marketListByGainer',
            'marketListByShareType',
            'sectorListUpdate',
            'sectorSummary',
            'distributionChartUpdate',
          ],
        ],
      ]);
    }
  }

  /// Closes [socketId] if the socket service is still there (at app or test
  /// shutdown it can be deleted before this service).
  static void _disconnect(String socketId) {
    if (!Get.isRegistered<WebSocketService>()) return;
    WebSocketService.instance.disconnect(socketId);
  }

  @override
  void onClose() {
    for (final worker in _exchangeWorkers) {
      worker.dispose();
    }
    _close();
    super.onClose();
  }
}
