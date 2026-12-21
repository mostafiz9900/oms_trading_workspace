import 'dart:async';

import 'package:candlesticks/candlesticks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/market_identifier.dart';
import 'package:oms_shared/app/data/models/response/historical_volume.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/time_sales_model.dart';
import 'package:trading_core/trading_core.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/repositories/market_chart_repository.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/quote/controllers/historical_volume_controller.dart';
import 'package:oms_shared/app/modules/quote/views/local_widgets/pro_candlestick_chart.dart';

import '../../../../helpers/fake_socket.dart';
import '../../../../helpers/fake_storage.dart';
import '../../../../helpers/test_env.dart';

class _Repo implements HomeRepository, MarketChartRepository {
  Future<ApiResponse<PriceTableResponse>?> Function(
    String tickerName,
    MarketIdentifier orderBook,
  )?
  onHistoricalVolume;

  @override
  Future<ApiResponse<PriceTableResponse>?> getHistoricalVolume(
    String tickerName,
    MarketIdentifier orderBook,
  ) {
    final handler = onHistoricalVolume;
    if (handler != null) return handler(tickerName, orderBook);
    return Future.value(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _QuietHomeController extends HomeController {
  _QuietHomeController(HomeRepository repo) : super(homeRepository: repo) {
    // The order-form fields onInit creates (onClose disposes them).
    disclosedQtyTextEditField = TextEditingController();
    qtyTextEditField = TextEditingController();
    minQtyTextEditField = TextEditingController();
    tradPriceTextEditField = TextEditingController();
    tradePriceFocusNode = FocusNode();
  }

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  Future<void> onReady() async {}
}

class _QuietHistory extends HistoricalVolumeController {
  _QuietHistory(MarketChartRepository repo) : super(repository: repo);

  @override
  // ignore: must_call_super
  void onInit() {}
}

/// Details → Chart tab (candlesticks package).
void main() {
  late HomeController home;

  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });
  setUp(() async {
    await clearTestStorage(); // the chosen timeframe is saved
    final repo = _Repo();
    Get.put<HomeRepository>(repo);
    Get.put(MarketSocketService());
    Get.put(CompaniesController());
    Get.put(MarketIndexController(repo));
    Get.put(
      WebSocketService(
        connector: FakeChannel.new,
        onlineChanges: const Stream.empty(),
      ),
    );
    home = Get.put<HomeController>(_QuietHomeController(repo));
    Get.put<HistoricalVolumeController>(_QuietHistory(repo));
  });
  tearDown(Get.reset);

  // Home's delayed timers must run out inside the test.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> tapTimeframe(WidgetTester tester, String label) async {
    final chip = find.byKey(ValueKey('tf_$label'));
    await tester.ensureVisible(chip);
    await tester.pump();
    await tester.tap(chip);
    await tester.pump();
  }

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const GetMaterialApp(home: Scaffold(body: ProCandlestickChart())),
    );
    await tester.pump();
  }

  String now(int min) {
    final t = DateTime.now();
    return '${t.hour.toString().padLeft(2, '0')}:'
        '${min.toString().padLeft(2, '0')}:00';
  }

  testWidgets('no trades today: a message, not an endless loader', (
    tester,
  ) async {
    await pump(tester);

    expect(find.textContaining('No trades today yet'), findsOne);
    expect(find.byType(Candlesticks), findsNothing);
    await finish(tester);
  });

  testWidgets('trades: candlestick chart with every timeframe', (tester) async {
    home.timeAndSales.addAll([
      TimeAndSalesModel(tst: now(1), p: 100, v: 5),
      TimeAndSalesModel(tst: now(2), p: 101, v: 5),
      TimeAndSalesModel(tst: now(7), p: 99, v: 5),
    ]);
    await pump(tester);

    // 1m (default) is a price line, not candles.
    expect(find.byKey(const ValueKey('chart_line')), findsOne);
    expect(find.byType(Candlesticks), findsNothing);

    await tapTimeframe(tester, '5m');
    final fiveMin = tester.widget<Candlesticks>(find.byType(Candlesticks));
    expect(fiveMin.candles, hasLength(2), reason: '5m: 2 buckets');
    expect(fiveMin.candles.first.close, 99, reason: 'newest first');
    expect(find.byKey(const ValueKey('chart_line')), findsNothing);

    await tapTimeframe(tester, '1m');
    expect(find.byKey(const ValueKey('chart_line')), findsOne);

    for (final label in ProCandlestickChart.timeframes.keys) {
      expect(find.byKey(ValueKey('tf_$label'), skipOffstage: false), findsOne);
    }
    await finish(tester);
  });

  // Details collapses its header on scroll: the tab gets less room.
  testWidgets('short tab (header expanded): no overflow, scrolls', (
    tester,
  ) async {
    home.timeAndSales.addAll([
      TimeAndSalesModel(tst: now(1), p: 100, v: 5),
      TimeAndSalesModel(tst: now(7), p: 101, v: 5),
    ]);
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    for (final height in [120.0, 240.0, 600.0]) {
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(height: height, child: const ProCandlestickChart()),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'height $height');
    }
    await finish(tester);
  });

  testWidgets('one candle only: its OHLC, no chart (package needs 2)', (
    tester,
  ) async {
    home.timeAndSales.add(TimeAndSalesModel(tst: now(1), p: 100, v: 5));
    await pump(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(Candlesticks), findsNothing);
    expect(find.textContaining('One candle so far'), findsOne);
    await finish(tester);
  });

  testWidgets('price header: last price, change, high / low', (tester) async {
    home.timeAndSales.addAll([
      TimeAndSalesModel(tst: now(1), p: 100, v: 5),
      TimeAndSalesModel(tst: now(7), p: 110, v: 5),
    ]);
    await pump(tester);

    expect(find.text('110.00'), findsWidgets);
    expect(find.text('+10.00 (+10.00%)'), findsOne);
    expect(find.textContaining('H 110.00  L 100.00'), findsOne);
    await finish(tester);
  });

  testWidgets('the chosen timeframe is remembered (tab left and reopened)', (
    tester,
  ) async {
    // Two 15-minute candles (one candle shows "One candle so far" instead
    // of the price header with the timeframe).
    home.timeAndSales.addAll([
      TimeAndSalesModel(tst: now(1), p: 100, v: 5),
      TimeAndSalesModel(tst: now(20), p: 110, v: 5),
    ]);
    final shown = ValueNotifier(true);
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: shown,
            builder: (_, show, _) =>
                show ? const ProCandlestickChart() : const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tapTimeframe(tester, '15m');

    shown.value = false; // another Details tab
    await tester.pump();
    shown.value = true; // back to Chart
    await tester.pump();

    expect(Get.isRegistered<HomeController>(), isTrue, reason: 'kept');
    expect(find.textContaining('· 15m'), findsOne);
    await finish(tester);
  });

  // Patched candlesticks (third_party/candlesticks/OMS_PATCHES.md).
  testWidgets('axis: prices with 2 decimals, no future month labels', (
    tester,
  ) async {
    home.timeAndSales.addAll([
      for (var m = 1; m <= 9; m++)
        TimeAndSalesModel(tst: now(m), p: 123.4567 + m, v: 5),
    ]);
    await pump(tester);
    await tapTimeframe(tester, '5m'); // candle axes (patched package)

    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
        .toList();
    final tooPrecise = RegExp(r'\d+\.\d{3,}');
    expect(texts.where(tooPrecise.hasMatch), isEmpty, reason: '$texts');
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final next = months[DateTime.now().month % 12];
    expect(texts.where((t) => t.contains(next)), isEmpty, reason: '$texts');
    await finish(tester);
  });

  testWidgets('live badge; "Latest" after scrolling back, which returns', (
    tester,
  ) async {
    final t = DateTime.now();
    home.timeAndSales.addAll([
      for (var i = 0; i < 90; i++)
        TimeAndSalesModel(
          tst:
              '${t.subtract(Duration(minutes: 90 - i)).hour.toString().padLeft(2, '0')}:'
              '${t.subtract(Duration(minutes: 90 - i)).minute.toString().padLeft(2, '0')}:00',
          p: 100.0 + i % 7,
          v: 5,
        ),
    ]);
    await pump(tester);
    expect(find.byKey(const ValueKey('chart_live')), findsOne);
    await tapTimeframe(tester, '5m');
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('chart_latest')), findsNothing);

    await tester.drag(find.byType(Candlesticks), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chart_latest')), findsOne);
    // Only the Latest pill renders `>>`; the built-in floating candlesticks
    // jump IconButton must not appear as a duplicate inside the chart.
    expect(find.byIcon(Icons.keyboard_double_arrow_right), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('chart_latest')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chart_latest')), findsNothing);

    await tester.drag(find.byType(Candlesticks), const Offset(300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('chart_reset')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chart_latest')), findsNothing);
    await finish(tester);
  });

  testWidgets('1D without history: says so', (tester) async {
    await pump(tester);

    await tapTimeframe(tester, '1D');

    expect(find.textContaining('No price history'), findsOne);
    await finish(tester);
  });

  testWidgets(
    '1D chart loads automatically and updates on stock switch without visiting Price Table',
    (tester) async {
      final repo = Get.find<HomeRepository>() as _Repo;
      final requested = <String>[];
      final responses = <MarketIdentifier, List<HistoricalVolume>>{
        101: [
          HistoricalVolume(
            date: '2026-12-06',
            open: 205,
            high: 215,
            low: 200,
            close: 210,
            volume: 1000,
          ),
          HistoricalVolume(
            date: '2026-12-05',
            open: 195,
            high: 205,
            low: 190,
            close: 200,
            volume: 900,
          ),
        ],
        202: [
          HistoricalVolume(
            date: '2026-12-06',
            open: 31,
            high: 36,
            low: 30,
            close: 35,
            volume: 5000,
          ),
          HistoricalVolume(
            date: '2026-12-05',
            open: 28,
            high: 32,
            low: 27,
            close: 30,
            volume: 4200,
          ),
        ],
      };
      repo.onHistoricalVolume = (ticker, ob) async {
        requested.add('$ticker#$ob');
        return ApiResponse.success(
          PriceTableResponse(
            data: responses[ob] ?? const [],
            orderbook: ob,
            success: true,
            tickerName: ticker,
          ),
        );
      };

      const stockA = MarketModel(
        orderBook: 101,
        shortName: 'GP',
        filterName: 'GP',
      );
      const stockB = MarketModel(
        orderBook: 202,
        shortName: 'ROBI',
        filterName: 'ROBI',
      );
      home.marketData = stockA;

      await pump(tester);
      await tapTimeframe(tester, '1D');
      await tester.pumpAndSettle();

      expect(requested, ['GP#101']);
      expect(find.text('210.00'), findsWidgets);

      // Switch directly to Stock B (without ever opening Price Table tab).
      await home.markerInfo(selectedMarket: stockB);
      await tester.pumpAndSettle();

      expect(requested, ['GP#101', 'ROBI#202']);
      expect(find.text('35.00'), findsWidgets);
      expect(find.text('210.00'), findsNothing);
      await finish(tester);
    },
  );

  testWidgets(
    'HistoricalVolumeController ignores stale response from previous stock and clears on empty',
    (tester) async {
      final repo = Get.find<HomeRepository>() as _Repo;
      final stockACompleter = Completer<ApiResponse<PriceTableResponse>?>();
      final stockBCompleter = Completer<ApiResponse<PriceTableResponse>?>();
      repo.onHistoricalVolume = (ticker, ob) {
        if (ob == 101) return stockACompleter.future;
        if (ob == 202) return stockBCompleter.future;
        return Future.value(
          ApiResponse.success(
            PriceTableResponse(
              data: const [],
              orderbook: ob,
              success: true,
              tickerName: ticker,
            ),
          ),
        );
      };

      final history = Get.find<HistoricalVolumeController>();
      final firstLoad = history.ensureLoadedFor('GP', 101);
      final secondLoad = history.ensureLoadedFor('ROBI', 202);

      // Newer stock B resolves first; older stock A resolves late.
      stockBCompleter.complete(
        ApiResponse.success(
          PriceTableResponse(
            data: [
              HistoricalVolume(
                date: '2026-12-06',
                open: 31,
                high: 36,
                low: 30,
                close: 35,
                volume: 5000,
              ),
            ],
            orderbook: 202,
            success: true,
            tickerName: 'ROBI',
          ),
        ),
      );
      await secondLoad;
      stockACompleter.complete(
        ApiResponse.success(
          PriceTableResponse(
            data: [
              HistoricalVolume(
                date: '2026-12-06',
                open: 205,
                high: 215,
                low: 200,
                close: 210,
                volume: 1000,
              ),
            ],
            orderbook: 101,
            success: true,
            tickerName: 'GP',
          ),
        ),
      );
      await firstLoad;

      expect(history.tickerName, 'ROBI');
      expect(history.allData.single.close, 35);

      // Switching to a stock with empty history must clear stale rows.
      await history.ensureLoadedFor('NEWCO', 303);
      expect(history.allData, isEmpty);
      expect(history.filteredData, isEmpty);
      await finish(tester);
    },
  );

  testWidgets(
    '1D error state offers Retry button and malformed dates never crash chartData',
    (tester) async {
      final repo = Get.find<HomeRepository>() as _Repo;
      var attempts = 0;
      repo.onHistoricalVolume = (ticker, ob) async {
        attempts++;
        if (attempts == 1) return null; // simulate network/API failure
        return ApiResponse.success(
          PriceTableResponse(
            data: [
              HistoricalVolume(
                date: '2026-12-06',
                open: 205,
                high: 215,
                low: 200,
                close: 210,
                volume: 1000,
              ),
              HistoricalVolume(
                date: 'not-a-date', // malformed row must be skipped safely
                open: 99,
                high: 99,
                low: 99,
                close: 99,
                volume: 10,
              ),
              HistoricalVolume(
                date: '2026-12-05',
                open: 195,
                high: 205,
                low: 190,
                close: 200,
                volume: 900,
              ),
            ],
            orderbook: ob,
            success: true,
            tickerName: ticker,
          ),
        );
      };

      home.marketData = const MarketModel(
        orderBook: 101,
        shortName: 'GP',
        filterName: 'GP',
      );

      await pump(tester);
      await tapTimeframe(tester, '1D');
      await tester.pumpAndSettle();

      expect(find.text('Could not load price history.'), findsOne);
      expect(find.byKey(const ValueKey('chart_retry')), findsOne);

      await tester.tap(find.byKey(const ValueKey('chart_retry')));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(find.text('210.00'), findsWidgets);
      expect(tester.takeException(), isNull);
      await finish(tester);
    },
  );

  testWidgets(
    'intraday header compares against YCP reference when available',
    (tester) async {
      home.marketData = const MarketModel(
        orderBook: 101,
        shortName: 'GP',
        reference: 100.0,
      );
      home.timeAndSales.addAll([
        TimeAndSalesModel(tst: now(1), p: 108, v: 5),
        TimeAndSalesModel(tst: now(2), p: 105, v: 5),
      ]);

      await pump(tester);

      // Even though intraday trades went 108 -> 105, stock is +5.00 (+5.00%)
      // vs YCP 100.00 — matching the Details header.
      expect(find.text('105.00'), findsWidgets);
      expect(find.text('+5.00 (+5.00%)'), findsOne);
      expect(tester.takeException(), isNull);
      await finish(tester);
    },
  );
}
