import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/companies_model.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/quote/views/local_widgets/quote_pro_stats_cards.dart';
import 'package:oms_shared/app/modules/quote/views/local_widgets/quote_top_details_section.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(initTestStorage);

  setUp(() async {
    await clearTestStorage();
    Get.reset();
    initTestAppConfig(exchangeMode: ExchangeMode.dseAndCse);
  });

  tearDown(Get.reset);

  group('QuoteFundamentalsFormat', () {
    test('uses server epsTtm directly and formats dividends & P/NAV accurately', () {
      final f = Fundamentals(
        epsTtm: 21.45,
        eps: Eps(ann: 24.5, q1: 6.2, q2: 5.1, q3: 4.8),
        cashDividend: 15,
        stockDividend: 5,
        nav: 50.0,
      );
      expect(QuoteFundamentalsFormat.effectiveEpsTtm(f), 21.45);
      expect(QuoteFundamentalsFormat.formatDividend(f), '15% C, 5% S');
      expect(QuoteFundamentalsFormat.formatPNav(300.0, f.nav), '6.00');
      expect(QuoteFundamentalsFormat.formatPNav(300.0, 0), '--');
      expect(
        QuoteFundamentalsFormat.volumeStrengthChip(
          const MarketModel(volume: 200000, month1AvgVol: 100000),
        ),
        '2.0x',
      );
    });
  });

  Future<({HomeController home, ValueNotifier<bool> show})> setup(
    WidgetTester tester,
  ) async {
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
    final show = ValueNotifier<bool>(false);
    addTearDown(show.dispose);
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ValueListenableBuilder<bool>(
              valueListenable: show,
              builder: (_, visible, _) => visible
                  ? QuoteTopDetailsSection(homeCon: Get.find<HomeController>())
                  : const SizedBox(),
            ),
          ),
        ),
      ),
    );
    final home = Get.put<HomeController>(HomeController(homeRepository: repo));
    home.marketData = const MarketModel(
      orderBook: 101,
      shortName: 'GP',
      fullName: 'Grameenphone Ltd.',
      shareType: 'A',
      sector: 'Telecommunication',
      open: 310.5,
      high: 318.0,
      low: 308.2,
      reference: 312.0,
      last: 315.4,
      volume: 1250400,
      month1AvgVol: 625200,
      trades: 1842,
      buyPending: 62000,
      sellPending: 38000,
      val: 394200000.0,
      wk52High: 380.0,
      wk52Low: 221.0,
      dl: 280.8,
      dh: 343.2,
    );
    home.company = CompaniesModel(
      symbol: 'GP',
      fundamentals: Fundamentals(
        peTtm: 11.2,
        peAudited: 12.6,
        epsTtm: 21.45,
        nav: 48.65,
        marketCap: 425000000000,
        paidUpCap: 13503000220,
        faceValue: 10,
        ttlShare: 1350300022,
        yrEnd: 'Dec',
        cashDividend: 15,
        stockDividend: 5,
        divYear: 2025,
        divYield: 4.12,
        eps: Eps(
          ann: 24.5,
          annYear: 2025,
          q1: 6.2,
          q1Year: 2026,
          q2: -1.4,
          q2Year: 2026,
          q3: 5.8,
          q3Year: 2026,
        ),
        nocfps: Eps(
          ann: 31.2,
          annYear: 2025,
          q1: 7.45,
          q1Year: 2026,
          q2: 14.5,
          q2Year: 2026,
          q3: -2.1,
          q3Year: 2026,
        ),
      ),
      shareHolding: ShareHolding(
        asOnDate: '2026-10-31',
        director: 90.0,
        govt: 0.0,
        institute: 4.2,
        foreign: 1.8,
        public: 4.0,
      ),
    );
    return (home: home, show: show);
  }

  testWidgets(
    'defaults to classic responsive view with fixed fundamentals and toggles to Pro cards with range/pressure bars & collapsible quarterly section',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final ctx = await setup(tester);
      ctx.show.value = true;
      await tester.pump();

      // Default: classic view with fixed data accuracy, short years, smart units & shareholding bar.
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('Circuit Low'), findsOneWidget);
      expect(find.text('Circuit High'), findsOneWidget);
      expect(find.text('39.42 Cr'), findsOneWidget); // smartMarketFormat Value
      expect(find.text("EPS Ann '25"), findsOneWidget);
      expect(find.text("NOCFPS Q1 '26"), findsOneWidget);
      expect(find.text("Div Yield '25"), findsOneWidget);
      expect(find.text('11.20'), findsOneWidget);
      expect(find.text('21.45'), findsOneWidget); // real epsTtm
      expect(find.text('7.45'), findsOneWidget); // real nocfps.q1
      expect(find.text('15% C, 5% S'), findsOneWidget);
      expect(find.text('4.12%'), findsOneWidget); // no '% csh'
      expect(find.byKey(const Key('shareholding_stacked_bar')), findsOneWidget);
      expect(find.text("TODAY'S TRADING"), findsNothing);

      // Tap layout toggle -> switches to Pro grouped cards view.
      await tester.tap(find.byKey(const Key('quote_stats_layout_toggle')));
      await tester.pump();

      expect(find.text("TODAY'S TRADING"), findsOneWidget);
      expect(find.text('VALUATION & CAPITAL'), findsOneWidget);
      expect(find.text('EPS & CASH FLOW (BDT)'), findsOneWidget);
      expect(find.text('Prev Close'), findsOneWidget);
      expect(find.text('Trade Value'), findsOneWidget);
      expect(find.text('Avg Price'), findsOneWidget);
      expect(find.byKey(const Key('quote_day_range_bar')), findsOneWidget);
      expect(find.byKey(const Key('quote_52w_range_bar')), findsOneWidget);
      final dayRect = tester.getRect(
        find.byKey(const Key('quote_day_range_bar')),
      );
      final week52Rect = tester.getRect(
        find.byKey(const Key('quote_52w_range_bar')),
      );
      expect(dayRect.top, week52Rect.top);
      expect(week52Rect.left, greaterThan(dayRect.right));
      expect(find.text('Low 308.20'), findsOneWidget);
      expect(find.text('High 318.00'), findsOneWidget);
      expect(find.byKey(const Key('quote_order_pressure_bar')), findsOneWidget);
      expect(find.text('Live Order Book'), findsOneWidget);
      expect(find.text('Buyers 62%'), findsOneWidget);
      expect(find.text('Sellers 38%'), findsOneWidget);
      expect(find.byKey(const Key('quote_eps_nocfps_table')), findsOneWidget);
      expect(find.text('12.60'), findsOneWidget); // Audited P/E
      expect(find.text('6.48'), findsOneWidget); // P/NAV = 315.4 / 48.65
      expect(find.text('Circuit Low'), findsOneWidget);
      expect(find.text('Circuit High'), findsOneWidget);
      expect(find.text('-1.40'), findsOneWidget);

      // Collapse quarterly EPS & Cash Flow card.
      await tester.tap(find.byKey(const Key('quote_pro_quarterly_toggle')));
      await tester.pump();
      expect(find.text('-1.40'), findsNothing);
      expect(find.text('Ann EPS: 24.50'), findsOneWidget);

      // Tap toggle again -> returns to classic view.
      await tester.tap(find.byKey(const Key('quote_stats_layout_toggle')));
      await tester.pump();

      expect(find.text('Open'), findsOneWidget);
      expect(find.text("TODAY'S TRADING"), findsNothing);
      expect(tester.takeException(), isNull);

      Get.delete<HomeController>(force: true);
      Get.delete<WebSocketService>(force: true);
      await tester.pump(const Duration(seconds: 6));
    },
  );

  testWidgets(
    'both classic and pro card views adapt to narrow 320px @ 1.5x text scale without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final ctx = await setup(tester);
      ctx.show.value = true;
      await tester.pump();

      expect(find.text('Open'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('quote_stats_layout_toggle')));
      await tester.pump();

      expect(find.text("TODAY'S TRADING"), findsOneWidget);
      expect(find.text('VALUATION & CAPITAL'), findsOneWidget);
      expect(find.text('EPS & CASH FLOW (BDT)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      Get.delete<HomeController>(force: true);
      Get.delete<WebSocketService>(force: true);
      await tester.pump(const Duration(seconds: 6));
    },
  );

  testWidgets('renders cleanly on tablet width (800px) and loading state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final ctx = await setup(tester);
    ctx.home.company = null;
    ctx.home.isCompanyLoading = true;
    ctx.show.value = true;
    await tester.pump();

    expect(find.byKey(const Key('company_fundamentals_loader')), findsOneWidget);
    expect(find.text('11.20'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('quote_stats_layout_toggle')));
    await tester.pump();

    expect(find.text("TODAY'S TRADING"), findsOneWidget);
    expect(tester.takeException(), isNull);

    Get.delete<HomeController>(force: true);
    Get.delete<WebSocketService>(force: true);
    await tester.pump(const Duration(seconds: 6));
  });
}
