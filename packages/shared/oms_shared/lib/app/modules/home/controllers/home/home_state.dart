part of '../home_controller.dart';

/// All HomeController state. Behaviour lives in the view-named mixins;
/// fields stay together here so their initialisation order is unchanged.
abstract class HomeState extends SuperController {
  HomeState({required this.homeRepository})
    : marketFavoritesRepository = homeRepository;

  final MarketSocketService marketService = Get.find<MarketSocketService>();

  // CompaniesController owns Dio clients and may be recreated by GetX after a
  // route lifecycle. Resolve it on use so Home never keeps a disposed instance.
  CompaniesController get companiesController =>
      Get.find<CompaniesController>();

  final WebSocketService _webSocketService = WebSocketService.instance;

  final HomeRepository homeRepository;

  final MarketFavoritesRepository marketFavoritesRepository;

  final marketIndexController = Get.find<MarketIndexController>();

  // Socket data storage
  final Map<String, String> _socketData = {};

  final Map<String, bool> _socketStatus = {};

  final Map<String, String> _socketUrls = {};

  //filter start
  final bioCon = Get.put(BiometricController(), tag: 'biometric_Con');

  final searchTextEditCont = TextEditingController();

  final double itemHeight = 100.0;

  final MarketSectorFilterStore _marketSectorFilterStore =
      MarketSectorFilterStore();

  String searchQuery = '';

  SideType selectBuySell = SideType.buy;

  //filter data

  var currentIndex = 0;

  var previousIndex = 0;

  late ZoomPanBehavior zoomPanBehavior;

  late TooltipBehavior tooltipBehavior;

  int currentTabIndex = 0;

  SideType2 buySellTabActive = SideType2.BUY;

  int selectFavCatId = 0;

  String? selectOrderType;

  String? selectType;

  String? selectValidity;

  List<MarketDepthModel> buys = [];

  List<MarketDepthModel> sells = [];

  List<IndexModel> indexList = <IndexModel>[];

  String selectedSn = 'DSEX';

  IndexModel? newArr;

  //time and salse
  List<TimeAndSalesModel> timeAndSales = [];

  List<TimeAndSalesModel> timeAndSalesHistory = [];

  List<NewsModel> news = [];

  List<NewsModel> newsSingleItem = [];

  bool isLoadTimeSales = false;

  // Market Socket Data (Your existing variables)
  MarketModel market = MarketModel();

  List<MarketModel> marketList = <MarketModel>[];

  List<MarketModel> marketListAll = <MarketModel>[];

  bool isMarket = false;

  bool _firstDataLoaded = false;

  final currentSession = "".obs;

  final MarketTickStore _marketTickStore = MarketTickStore();

  final MarketStatisticsAggregator _marketStatistics =
      MarketStatisticsAggregator();

  UserProfile userInfo = UserProfile();

  var isUserInfoLoaded = false;

  /// Bumped whenever [clearUserSessionState] runs so any in-flight async
  /// startup / socket / API callback from the outgoing session aborts cleanly.
  int _sessionGeneration = 0;

  var currentTabIndexQuote = 0;

  var currentTabIndexPortfolio = 0;

  final watchlistTextEditField = TextEditingController();

  late TextEditingController disclosedQtyTextEditField;

  late TextEditingController qtyTextEditField;

  late TextEditingController minQtyTextEditField;

  late TextEditingController tradPriceTextEditField;

  late FocusNode tradePriceFocusNode;

  double tradPrice = 0.0;

  /// Listens to the DSE/CSE selection (see [reloadMarketForExchange]).
  Worker? _exchangeWorker;
  final List<Worker> _scopeExchangeWorkers = [];

  int _priceCents = 0;

  /// True once the user manually edits, steps (+/-), or taps depth for the
  /// current Limit price; reset when a new stock is selected (Option 1).
  bool _userEditedTradePrice = false;

  /// True once the current side's Limit price has been auto-seeded from live
  /// market depth, preventing later depth ticks from jumping under the user.
  bool _limitPricePopulatedFromDepth = false;

  /// Fallback price (`LTP / Close / Reference`) saved on [setInitialPrice] so
  /// empty-depth sides keep a valid default price instead of 0.00.
  double? _fallbackInitialPrice;

  var totalAmount = 0.0;

  //না, এই সেকশনটি (didChangeAppLifecycleState) আর একদমই থাকবে না!

  // ================= end index socket ========================
  var timerCont = Get.put<TokenController>(TokenController());

  bool isShowTimeSalesChart = false;

  // Message buckets for market movement

  List<Bucket> buckets = [
    Bucket('< -10', double.negativeInfinity, -10),
    Bucket('-10-7', -10, -7),
    Bucket('-7-5', -7, -5),
    Bucket('-5-2', -5, -2),
    Bucket('-2-0', -2, 0),
    Bucket('0', 0, 0, isCenter: true),
    Bucket('0-2', 0, 2),
    Bucket('2-5', 2, 5),
    Bucket('5-7', 5, 7),
    Bucket('7-10', 7, 10),
    Bucket('> 10', 10, double.infinity),
  ];

  // ক্লাসের শুরুতে ভ্যারিয়েবল ডিক্লেয়ার করুন
  // চার্ট ডেটা প্রসেস করার ক্লিন ফাংশন
  List<Map<String, dynamic>> chartData = [];

  List<Map<String, dynamic>> chartDataShareType = [];

  final MarketSectorSummaryAggregator _sectorSummaryAggregator =
      MarketSectorSummaryAggregator();

  final MarketSnapshotAnalytics _marketSnapshotAnalytics =
      MarketSnapshotAnalytics();

  List<SectorDataModel> sectorSummaryList = [];

  /// Set by a DSE/CSE switch: the sector details screen (a snapshot
  /// otherwise) is refreshed once the new exchange's sectors are computed.
  bool _refreshSectorSummaryAfterSwitch = false;

  Timer? _marketUpdateTimer;

  DateTime _lastListUpdateTime = DateTime.now();

  DateTime _lastHeavyTaskTime = DateTime.now();
  bool _heavyAnalyticsDirty = false;
  bool _watchlistDirty = false;

  //  Distribution Chart এর জন্য ভেরিয়েবল
  List<int> distributionCounts = [];

  int distributionTotal = 0;

  int distributionMaxCount = 0;

  //  সেফটি হেল্পার: ডুপ্লিকেট এড়ানোর জন্য লিস্টে টিক আপডেট বা ইনসার্ট করা

  // call this after you update _marketMap and marketList
  //  ১. O(1) স্পিড এবং জিরো-ল্যাগের জন্য Map এবং ValueNotifier
  final List<MarqueeHolder> marqueeList = [];

  DateTime? lastIndexUpdateTime;

  DateTime _lastIndexUIUpdateTime = DateTime.now();

  Timer? _indexUpdateTimer;

  bool isMarketDepthExpanded = false;

  int Function(int, int) calc = (a, b) => a + b;

  bool isCreateFavCat = false;

  bool isAddFavCat = false;

  var shortName = '';

  List<FavMarketResponse> favMarketData = [];

  List<MarketModel> favMarketParseList = [];

  List<FavMarketResponse> favAllMarketData = [];

  var selectedTableId = 0;

  bool loadingFav = false;

  bool isGetFavCat = false;

  final favCatList = <FavouriteModel>[];

  // chart data

  // process incoming tick / market data

  //2nd grop by

  // end
  Map<String, Map<String, int>> sectorCounts = {};

  Map<int, Map<String, dynamic>> stockDataMap = {};

  // convert sector summary to chart-friendly format

  //2nd one

  //new task end
  UserBalance? userBalanceData;

  // 🚀 লোডারের জন্য নতুন ভেরিয়েবল
  bool isUserBalanceLoading = false;

  List<int> tabHistory = [0];

  CompaniesModel? company;

  bool isCompanyLoading = false;

  DividendModel? dividendObj;

  Map<String, EpsModel> epsData = {};

  MarketModel marketData = MarketModel();

  int totalBuyQty = 0;

  int totalSalesQty = 0;

  // =========================================================================
  // =========================================================================
  var userOrder = UserOrderModel();

  List<UserOrder> userOrderList = [];

  List<OrderAlertModel> orderAlertsList = [];

  bool isLoadingUserOrder = false;

  bool isOrderConfirmLoading = false;

  /// Releases the order button if the server never answers an order.
  Timer? _orderResponseTimer;
  Timer? _orderListRefreshTimer;
  final Set<String> _inFlightOrderActions = <String>{};

  final _timeSalesThrottle = UpdateThrottle();
  // Depth can tick many times a second; redraw at most ~4×/s (the latest
  // book is always drawn by the trailing run). DSE and CSE share it.
  final _marketDepthThrottle = UpdateThrottle(
    interval: const Duration(milliseconds: 250),
  );

  void _endOrderConfirmLoading() {
    _orderResponseTimer?.cancel();
    isOrderConfirmLoading = false;
    update(['order_confirm_btn']);
  }

  /// Exchange an order is on: its `exchange` field, else the house's default
  /// (DSE): orders from before the field existed are DSE orders.
  StockExchange exchangeOfOrder(UserOrder order) =>
      switch (order.exchange?.toUpperCase()) {
        'CSE' => StockExchange.cse,
        'DSE' => StockExchange.dse,
        _ => AppConfig.defaultExchange,
      };

  /// Modify / cancel / duplicate / status of [order] are sent only while its
  /// exchange is selected: the stock is looked up in the selected feed and
  /// order book ids repeat between exchanges. Single-exchange houses: always.
  bool canActOnOrder(
    UserOrder order, {
    ExchangeScope scope = ExchangeScope.quoteTrade,
  }) =>
      !AppConfig.hasBothExchanges ||
      exchangeOfOrder(order) == ExchangeService.currentFor(scope);

  /// Shown when [order] is on the exchange that is not selected.
  String orderOnOtherExchangeMessage(
    UserOrder order, {
    ExchangeScope scope = ExchangeScope.quoteTrade,
  }) {
    final name = exchangeOfOrder(order).name.toUpperCase();
    return 'This order is on $name. Switch to $name to modify, cancel or '
        'duplicate it.';
  }

  /// `exchange` of an order request (`DSE` / `CSE`); one order socket trades
  /// both, as in the web trader.
  String get orderExchange => ExchangeService.current.name.toUpperCase();

  String orderExchangeFor(ExchangeScope scope) =>
      ExchangeService.currentFor(scope).name.toUpperCase();

  bool get _isCseOrder => ExchangeService.current == StockExchange.cse;

  bool isCseOrderFor(ExchangeScope scope) =>
      ExchangeService.currentFor(scope) == StockExchange.cse;

  /// `cse_trader_code` of an order request: the user's code on CSE, else null.
  String? get orderCseTraderCode =>
      _isCseOrder ? userInfo.userDetail?.cseTraderCode : null;

  String? orderCseTraderCodeFor(ExchangeScope scope) =>
      isCseOrderFor(scope) ? userInfo.userDetail?.cseTraderCode : null;

  /// Session of the selected exchange's feed (CSE has its own).
  String get orderSession => CseMarketService.isShown
      ? Get.find<CseMarketService>().session.value
      : currentSession.value;

  /// Like [orderSession] for [scope]: CSE's own feed only on a house on both
  /// exchanges (a CSE-only house has one feed: this controller's).
  String orderSessionFor(ExchangeScope scope) =>
      isCseOrderFor(scope) && _cseFeedApart
      ? Get.find<CseMarketService>().session.value
      : currentSession.value;

  static const cseTraderCodeMissingMessage =
      'Your account has no CSE trader code. Please contact your broker.';

  /// A CSE order needs the user's CSE trader code; without it nothing is sent
  /// and the user is told why. True when the order must stop here.
  bool _blockCseOrderWithoutTraderCode({
    ExchangeScope scope = ExchangeScope.quoteTrade,
  }) {
    if (!isCseOrderFor(scope)) return false;
    final code = userInfo.userDetail?.cseTraderCode;
    if (code != null && code.isNotEmpty) return false;
    _showOrderAlert('Order not sent', cseTraderCodeMissingMessage);
    return true;
  }

  /// Shown when an order would go out with no quantity.
  static const zeroQtyMessage = 'Quantity must be more than 0.';
  static const zeroPriceMessage = 'Price must be more than 0.';

  /// An order (new, replace, duplicate) is never sent with a quantity of 0
  /// or less (empty / non-numeric input parses as 0); the user is told why.
  bool _orderQtyValid(int qty) {
    if (qty > 0) return true;
    _showOrderAlert('Order not sent', zeroQtyMessage);
    return false;
  }

  /// A new order is never sent with a price of 0 (0, 0.0, 0.00, empty or not
  /// a number). Replace / duplicate are not checked: a Market order can
  /// carry a limit of 0 there.
  bool _orderPriceValid(String text) {
    final parsed = double.tryParse(text.trim().replaceAll(',', '')) ?? 0;
    if (parsed.isFinite && parsed > 0) return true;
    _showOrderAlert('Order not sent', zeroPriceMessage);
    return false;
  }

  /// Shows an order alert right away. GetX shows one snackbar at a time and
  /// queues the rest, so behind the persistent "No internet" bar an alert
  /// stayed hidden and then replayed once per tap after reconnecting.
  Future<void> _showOrderAlert(
    String title,
    String message, {
    Color color = Colors.red,
  }) async {
    if (Get.isSnackbarOpen) await Get.closeCurrentSnackbar();
    Get.snackbar(
      title,
      message,
      backgroundColor: color,
      colorText: Colors.white,
    );
  }

  /// Connectivity check for order actions that always tells the user why
  /// nothing was sent.
  Future<bool> _orderNetworkAvailable() async {
    if (await NetworkUtil.isConnected()) return true;
    await _showOrderAlert(
      "No Internet",
      "Request not sent. Please check your internet connection.",
    );
    return false;
  }

  OrderStatusDetailsModel orderStatusDetails = OrderStatusDetailsModel();

  // Filter and Sorting state variables (No .obs needed)
  String selectedInstrument = 'All';

  bool isAscendingOrderList = true;

  String favCurrentViewMode = 'Default';

  final List<String> viewModes = ['Default', 'Small', 'Classic'];

  // Implemented by the view mixins; declared here so the mixins can call
  // each other.
  Future<void> loadTabData(int index);
  Future<void> _initializeOrderConfirmWebSocket();
  Future<void> _initializeUserBalanceWebSocket();
  void _handleMarketMessage(dynamic message);
  void _resetMarketState();
  void _initializeFilters();
  void _handleIndexMessage(String message);
  void _handleNewsTimeSalesMessage(String message);
  void subscribeTimeAndSales(String tp, String tid, String ob);
  void _handleMarketDepthMessage(String message);
  void _sendMarketDepthPayload(String type, MarketIdentifier orderbookId);
  void _sendDseDepthPayload(String type, MarketIdentifier orderbookId);
  Future<void> manageMarketDepth(
    MarketIdentifier newOrderBookId, {
    MarketModel? selectedMarket,
  });
  bool sendMessage(String socketId, String message);
  bool isSocketConnected(String socketId);
  bool get isOrderConfirmConnected;
  Future<void> _waitForOrderSocket();
  Future<void> getFavoriteAllMarketData();
  void selectTable(int tableId);
  Future<void> getFavCategory();
  void userBalance();
  void _handleUserBalanceMessage(dynamic message);
  void loadComanyDividentEPS(String shortName);
  void _syncHistoricalVolume(MarketModel market);
  void _flushPendingTabWork();
  void goBottomNabBarPage(
    int index,
    MarketIdentifier orderBookId, {
    ExchangeScope sourceScope = ExchangeScope.quoteTrade,
    MarketModel? selectedMarket,
    StockExchange? targetExchange,
  });
  Future<void> markerInfo({MarketModel? selectedMarket});
  Future<void> restoreSelectedInstrumentIfAvailable();
  void _markExplicitQuoteSelection({StockExchange? targetExchange});
  bool _switchIsPartOfPick();
  void _resetQuoteForExchange();
  bool get _quoteReselectPending;
  void _rebuildFavAfterExchangeSwitch();
  void _cancelFavPendingWork();
  void onShownFeedFlushed();
  Future<void> _selectQuoteAfterExchangeSwitch();
  void getUserInfo();
  MarketModel getMarketByOrderBookId(
    MarketIdentifier orderBookId, {
    bool isCse = false,
  });
  void _handleOrderConfirmMessage(String message);
  Future<void> getUserOrder();
  int? _parseNullableInt(String value);
  void setInitialPrice(double? reference);
  void syncAutoLimitPriceOnFirstDepth();
  void calculateTotal();
  double? get autoOrderPrice;
  void clearAllFields();
  void clearOrderQtyFields();

  /// A house on both exchanges with the CSE feed in its own service: this
  /// controller's feed is always DSE and is never cleared for CSE.
  bool get _cseFeedApart =>
      AppConfig.hasBothExchanges && Get.isRegistered<CseMarketService>();

  /// Explicitly selected Quote/Trade stock, stored independently by exchange.
  /// The old orderBookId keys are intentionally not read: they could have
  /// been written by the previous index-0 auto-selection behavior.
  String get _selectedOrderBookKey => CseMarketService.isShown
      ? StorageConstants.selectedQuoteOrderBookCse
      : StorageConstants.selectedQuoteOrderBookDse;

  /// The feed the market screens show: CSE (its own service) while a house
  /// on both exchanges has CSE selected, else this controller's DSE feed.
  MarketFeedView get shownMarket =>
      CseMarketService.isShown && Get.isRegistered<CseMarketService>()
      ? Get.find<CseMarketService>()
      : _dseFeedView;

  /// Feed selected by a page scope. Quote and Trade share [shownMarket];
  /// other screens read their own independent exchange selection.
  MarketFeedView marketFeedFor(ExchangeScope scope) =>
      CseMarketService.isShownFor(scope) && Get.isRegistered<CseMarketService>()
      ? Get.find<CseMarketService>()
      : _dseFeedView;

  /// Feed that owns [exchange]'s quotes, regardless of which exchange any
  /// page currently displays. Used to validate Quote/Trade switches.
  MarketFeedView? marketFeedForExchange(StockExchange exchange) {
    if (exchange == StockExchange.cse) {
      return Get.isRegistered<CseMarketService>()
          ? Get.find<CseMarketService>()
          : null;
    }
    return _dseFeedView;
  }

  /// Checks the DSE tick store directly so validation does not depend on the
  /// throttled UI quote-list flush.
  bool dseStoreHasListing(MarketModel source) =>
      MarketListingMatcher.findSameListing(source, _marketTickStore.quotes) !=
      null;

  /// Raw tick-store quotes of the currently shown Quote/Trade exchange so
  /// post-switch re-selection can resolve immediately even before the 500ms
  /// list flush runs.
  Iterable<MarketModel> get _shownStoreQuotes =>
      CseMarketService.isShown && Get.isRegistered<CseMarketService>()
      ? Get.find<CseMarketService>().storeQuotes
      : _marketTickStore.quotes;

  MarketFeedView get marketOverviewFeed => marketFeedFor(ExchangeScope.market);
  MarketFeedView get favoritesFeed => marketFeedFor(ExchangeScope.favorites);
  MarketFeedView get portfolioFeed => marketFeedFor(ExchangeScope.portfolio);
  MarketFeedView get searchFeed => marketFeedFor(ExchangeScope.search);

  late final MarketFeedView _dseFeedView = _HomeFeedView(this);
}

/// This controller's own feed (DSE), read as a [MarketFeedView]; reads the
/// same fields the market screens read before.
class _HomeFeedView implements MarketFeedView {
  _HomeFeedView(this._home);

  final HomeState _home;

  @override
  List<MarketModel> get quotes => _home.marketList;
  @override
  List<MarqueeHolder> get marqueeList => _home.marqueeList;
  @override
  List<Map<String, dynamic>> get chartData => _home.chartData;
  @override
  List<Map<String, dynamic>> get chartDataShareType => _home.chartDataShareType;
  @override
  List<SectorDataModel> get sectorSummaryList => _home.sectorSummaryList;
  @override
  List<int> get distributionCounts => _home.distributionCounts;
  @override
  int get distributionTotal => _home.distributionTotal;
  @override
  int get distributionMaxCount => _home.distributionMaxCount;
  @override
  RxString get session => _home.currentSession;
  @override
  List<MarketDepthModel> get buys => _home.buys;
  @override
  List<MarketDepthModel> get sells => _home.sells;
  @override
  List<TimeAndSalesModel> get timeAndSales => _home.timeAndSales;
  @override
  List<TimeAndSalesModel> get timeAndSalesHistory => _home.timeAndSalesHistory;
  @override
  List<NewsModel> get newsSingleItem => _home.newsSingleItem;
}
