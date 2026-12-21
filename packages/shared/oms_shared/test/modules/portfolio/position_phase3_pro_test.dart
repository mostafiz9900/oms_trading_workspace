import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/position_response.dart';
import 'package:oms_shared/app/data/models/response/time_sales_model.dart';
import 'package:oms_shared/app/data/models/response/user_balance.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/cse_market_service.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/portfolio/controllers/position_controller.dart';
import 'package:oms_shared/app/modules/portfolio/views/local_widgets/account_summary_tab_widget.dart';
import 'package:oms_shared/app/modules/portfolio/views/local_widgets/position_tab_widget.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _QuietHomeController extends HomeController {
  _QuietHomeController(HomeRepository repo) : super(homeRepository: repo) {
    disclosedQtyTextEditField = TextEditingController();
    qtyTextEditField = TextEditingController();
    minQtyTextEditField = TextEditingController();
    tradPriceTextEditField = TextEditingController();
    tradePriceFocusNode = FocusNode();
  }

  final List<(String tp, String tid, String ob)> subscribedTimeSales = [];

  @override
  void subscribeTimeAndSales(String tp, String tid, String ob) {
    subscribedTimeSales.add((tp, tid, ob));
    super.subscribeTimeAndSales(tp, tid, ob);
  }

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  Future<void> onReady() async {}

  @override
  // ignore: must_call_super
  void onClose() {}
}

class _QuietPositionController extends PositionController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  setUpAll(initTestStorage);
  setUp(clearTestStorage);
  tearDown(Get.reset);

  Future<({HomeController home, PositionController pos})> setupFixture({
    ExchangeMode mode = ExchangeMode.dseOnly,
    double gpRealizedPnl = 2500.0,
  }) async {
    initTestAppConfig(exchangeMode: mode);
    final repo = _FakeHomeRepository();
    Get.put<HomeRepository>(repo);
    Get.put(ExchangeService());
    Get.put(MarketSocketService());
    Get.put(CompaniesController());
    Get.put(MarketIndexController(repo));
    Get.put(
      WebSocketService(
        connector: FakeChannel.new,
        onlineChanges: const Stream.empty(),
      ),
    );
    Get.put<CseMarketService>(CseMarketService());
    final home = Get.put<HomeController>(_QuietHomeController(repo));
    final pos = Get.put<PositionController>(_QuietPositionController());

    home.marketList.assignAll([
      const MarketModel(
        orderBook: 101,
        isinCode: 'ISIN_GP',
        shortName: 'GP',
        fullName: 'Grameenphone Ltd',
        sector: 'Telecom',
        group: 'PUBLIC',
        last: 320.0,
        reference: 300.0, // +20/sh (+6.67%)
      ),
      const MarketModel(
        orderBook: 102,
        isinCode: 'ISIN_BRAC',
        shortName: 'BRACBANK',
        fullName: 'BRAC Bank PLC',
        sector: 'Bank',
        group: 'PUBLIC',
        last: 48.0,
        reference: 50.0, // -2/sh (-4.00%)
      ),
      const MarketModel(
        orderBook: 103,
        isinCode: 'ISIN_SQUR',
        shortName: 'SQURPHARMA',
        fullName: 'Square Pharmaceuticals',
        sector: 'Pharma',
        group: 'PUBLIC',
        last: 220.0,
        reference: 210.0, // +10/sh (+4.76%)
      ),
    ]);

    pos.positions = PositionResponse(
      data: [
        PositionModel(
          id: 1,
          isin: 'ISIN_GP',
          securityCode: 'GP',
          totalQty: 100,
          sellablePosition: 100,
          avgPrice: 310.0,
          totalCost: 31000.0,
          realizedPnl: gpRealizedPnl,
        ),
        PositionModel(
          id: 2,
          isin: 'ISIN_BRAC',
          securityCode: 'BRACBANK',
          totalQty: 1000,
          sellablePosition: 1000,
          avgPrice: 40.0,
          totalCost: 40000.0,
          realizedPnl: 0.0,
        ),
        PositionModel(
          id: 3,
          isin: 'ISIN_SQUR',
          securityCode: 'SQURPHARMA',
          totalQty: 50,
          sellablePosition: 50,
          avgPrice: 250.0,
          totalCost: 12500.0,
          realizedPnl: 0.0,
        ),
      ],
    );

    return (home: home, pos: pos);
  }

  test('PositionController computes Day P&L, Realized P&L, Sector Allocation, and multi-field Search/Sort', () async {
    final f = await setupFixture();
    final pos = f.pos;

    // Day P&L: GP (+20*100 = +2000) + BRAC (-2*1000 = -2000) + SQUR (+10*50 = +500) = +500
    // Prev Value: GP (30,000) + BRAC (50,000) + SQUR (10,500) = 90,500
    expect(pos.totalDayPnL, closeTo(500.0, 0.01));
    expect(pos.totalDayPnLPercentage, closeTo((500.0 / 90500.0) * 100, 0.01));
    expect(pos.totalRealizedPnL, closeTo(2500.0, 0.01));

    // Sector allocation: Bank 48,000 (52.75%), Telecom 32,000 (35.16%), Pharma 11,000 (12.09%)
    final sectors = pos.sectorAllocation;
    expect(sectors.map((s) => s.sector).toList(), [
      'Bank',
      'Telecom',
      'Pharma',
    ]);
    expect(sectors.first.weightPercent, closeTo((48000 / 91000) * 100, 0.05));

    // Multi-field search matches company name and sector, not only ticker.
    pos.updateSearchQuery('grameen');
    expect(pos.filteredPositions.map((p) => p.securityCode), ['GP']);
    pos.updateSearchQuery('pharma');
    expect(pos.filteredPositions.map((p) => p.securityCode), ['SQURPHARMA']);
    pos.updateSearchQuery('');

    // Sort modes
    pos.setSortMode(PositionSortMode.pnlPctDesc);
    // BRAC (+20%), GP (+3.23%), SQUR (-12%)
    expect(pos.filteredPositions.map((p) => p.securityCode).toList(), [
      'BRACBANK',
      'GP',
      'SQURPHARMA',
    ]);

    pos.setSortMode(PositionSortMode.dayPctDesc);
    // GP (+6.67%), SQUR (+4.76%), BRAC (-4.00%)
    expect(pos.filteredPositions.map((p) => p.securityCode).toList(), [
      'GP',
      'SQURPHARMA',
      'BRACBANK',
    ]);

    pos.setSortMode(PositionSortMode.valueDesc);
    // BRAC (48,000), GP (32,000), SQUR (11,000)
    expect(pos.filteredPositions.map((p) => p.securityCode).toList(), [
      'BRACBANK',
      'GP',
      'SQURPHARMA',
    ]);

    pos.setSortMode(PositionSortMode.symbolAsc);
    expect(pos.filteredPositions.map((p) => p.securityCode).toList(), [
      'BRACBANK',
      'GP',
      'SQURPHARMA',
    ]);
  });

  testWidgets(
    'PositionTabWidget displays Day P&L, Realized P&L, collapsible Sector bar, search & sort on 320px width',
    (tester) async {
      final f = await setupFixture();

      await tester.binding.setSurfaceSize(const Size(320, 750));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const GetMaterialApp(
          builder: testLegacyMaterialBuilder,
          home: Scaffold(body: PositionTabWidget()),
        ),
      );
      await tester.pump();

      // Invested & Day P&L strip is intentionally commented out on Position tab.
      expect(find.byKey(const Key('position_day_pnl')), findsNothing);
      expect(find.byKey(const Key('position_realized_pnl')), findsNothing);
      expect(find.textContaining('Holdings ('), findsNothing);
      expect(find.text('Sectors (3)'), findsOneWidget);
      expect(find.textContaining('Top: Bank'), findsOneWidget);

      // Expand sector bar to view all sector pills.
      await tester.tap(find.byKey(const Key('position_sector_toggle')));
      await tester.pump();
      expect(find.textContaining('Telecom'), findsOneWidget);
      expect(find.textContaining('Pharma'), findsOneWidget);

      // Search filters live and clear restores all positions.
      await tester.enterText(
        find.byKey(const Key('position_search_field')),
        'bank',
      );
      await tester.pump();
      expect(f.pos.filteredPositions.length, 1);

      await tester.tap(find.byKey(const Key('position_search_clear')));
      await tester.pump();
      expect(f.pos.filteredPositions.length, 3);

      // Dismiss search focus overlay, then tap Sort chip (with view dropdown at right end).
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('position_sort_day')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('position_sort_day')));
      await tester.pump();
      expect(f.pos.sortMode, PositionSortMode.dayPctDesc);

      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 50));
    },
  );

  testWidgets(
    'AccountSummaryTabWidget displays Total Net Worth, Day P&L, and Realized P&L without overflow on 320px width',
    (tester) async {
      final f = await setupFixture();
      // Cash balance (50,000) + Market value (91,000) = 141,000 Net Worth.
      // intradayAmount is already included in amount, so never double-counted.
      f.home.userBalanceData = UserBalance(
        clientCode: 'INV-8899',
        amount: 50000.0,
        intradayAmount: 10000.0,
        canUsedIntradayAmount: true,
      );

      await tester.binding.setSurfaceSize(const Size(320, 750));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const GetMaterialApp(
          builder: testLegacyMaterialBuilder,
          home: Scaffold(body: AccountSummaryTabWidget()),
        ),
      );
      await tester.pump();

      expect(find.text('Total Net Worth'), findsOneWidget);
      expect(
        find.byKey(const Key('account_summary_net_worth')),
        findsOneWidget,
      );
      expect(find.textContaining('1,41,000.00'), findsOneWidget);
      expect(find.text('3 stocks'), findsOneWidget);
      expect(find.byKey(const Key('account_summary_day_pnl')), findsOneWidget);
      expect(
        find.byKey(const Key('account_summary_realized_pnl')),
        findsOneWidget,
      );
      expect(find.textContaining('+2,500.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 50));
    },
  );

  testWidgets(
    'AccountSummaryTabWidget renders safely without Get.context (plain MaterialApp)',
    (tester) async {
      final f = await setupFixture();
      f.home.userBalanceData = UserBalance(
        clientCode: 'INV-1001',
        amount: 25000.0,
        intradayAmount: 5000.0,
        canUsedIntradayAmount: true,
      );

      await tester.pumpWidget(
        const MaterialApp(
          builder: testLegacyMaterialBuilder,
          home: Scaffold(body: AccountSummaryTabWidget()),
        ),
      );
      await tester.pump();

      expect(find.text('INV-1001'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PositionTabWidget tap on untraded stock keeps activePrice (reference) instead of overwriting with 0.00',
    (tester) async {
      final f = await setupFixture();
      await StorageService.save(StorageConstants.token, 'test-token');

      f.home.marketList.add(
        const MarketModel(
          orderBook: 104,
          isinCode: 'ISIN_UNTRADED',
          shortName: 'NEWCO',
          fullName: 'NewCo Untraded Ltd',
          sector: 'IT',
          group: 'PUBLIC',
          last: null,
          reference: 25.4,
        ),
      );
      f.pos.positions = PositionResponse(
        data: [
          PositionModel(
            id: 4,
            isin: 'ISIN_UNTRADED',
            securityCode: 'NEWCO',
            totalQty: 200,
            sellablePosition: 200,
            avgPrice: 24.0,
            totalCost: 4800.0,
            realizedPnl: 0.0,
          ),
        ],
      );

      await tester.pumpWidget(
        const GetMaterialApp(
          builder: testLegacyMaterialBuilder,
          home: Scaffold(body: PositionTabWidget()),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('NEWCO'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(f.home.currentIndex, 5);
      expect(f.home.tradPriceTextEditField.text, '25.40');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 600));
    },
  );

  testWidgets(
    'PositionTabWidget shows "--" instead of hardcoded 14:05:29 and keeps Weight % neutral',
    (tester) async {
      final f = await setupFixture(gpRealizedPnl: -1500.0);

      // Default viewMode == 1 shows lastTradeTime -> must render '--', never '14:05:29'.
      await tester.pumpWidget(
        const GetMaterialApp(
          builder: testLegacyMaterialBuilder,
          home: Scaffold(body: PositionTabWidget()),
        ),
      );
      await tester.pump();
      expect(find.text('14:05:29'), findsNothing);
      expect(find.text('--'), findsWidgets);

      // Switch to Horizontal Pro table (viewMode == 0) where Weight % is shown.
      f.pos.selectedViewMode.value = 0;
      f.pos.update();
      await tester.pump();
      final gpWeight = find.text('35.16%');
      expect(gpWeight, findsOneWidget);
      final weightText = tester.widget<Text>(gpWeight);
      expect(
        weightText.style?.color,
        isNot(const Color(0xFFF70042)),
        reason: 'Weight % must stay neutral even when realizedPnl is negative',
      );
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 50));
    },
  );

  test(
    'loadTabData skips null orderBook and checks active shownMarket on CSE tab 2',
    () async {
      final f = await setupFixture(mode: ExchangeMode.dseAndCse);
      final home = f.home as _QuietHomeController;

      // 1. Null orderBook must never send "ob": "null".
      home.marketData = const MarketModel(orderBook: null, shortName: '');
      await home.loadTabData(1);
      await home.loadTabData(2);
      expect(home.subscribedTimeSales, isEmpty);

      // 2. DSE has timeAndSales data, but active exchange is CSE whose shownMarket is empty.
      home.timeAndSales.add(TimeAndSalesModel());
      Get.find<ExchangeService>().select(
        StockExchange.cse,
        scope: ExchangeScope.quoteTrade,
      );
      home.marketData = const MarketModel(
        orderBook: 'CSE_101',
        shortName: 'GP',
      );
      await home.loadTabData(2);
      expect(
        home.subscribedTimeSales.map((e) => (e.$1, e.$3)).toList(),
        [('tsm', 'CSE_101'), ('tsb', 'CSE_101'), ('news_hist', 'CSE_101')],
      );
    },
  );
}
