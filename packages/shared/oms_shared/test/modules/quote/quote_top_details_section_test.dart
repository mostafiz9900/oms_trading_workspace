import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/models/response/companies_model.dart';
import 'package:oms_shared/app/data/models/response/fav_market_response.dart';
import 'package:oms_shared/app/data/models/response/favourite_model.dart';
import 'package:oms_shared/app/data/models/response/market_depth_model.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/quote/views/local_widgets/quote_pro_stats_cards.dart';
import 'package:oms_shared/app/modules/quote/views/local_widgets/quote_top_details_section.dart';
import 'package:oms_shared/app/modules/quote/views/local_widgets/related_item_watchlist.dart';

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
          details: Details(
            ann: Ann(diff: 1.66, val: 24.5, year: 2025),
            q1: Ann(diff: 0.06, val: 6.2, year: 2026),
            q2: Ann(diff: -0.56, val: -1.4, year: 2026),
            q3: Ann(diff: 0.19, val: 5.8, year: 2026),
          ),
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
          details: Details(
            ann: Ann(diff: -6.36, val: 31.2, year: 2025),
            q1: Ann(diff: 2.6, val: 7.45, year: 2026),
          ),
        ),
      ),
      shareHolding: ShareHolding(
        asOnDate: '2026-10-31',
        director: 90.0,
        govt: 0.0,
        institute: 4.2,
        foreign: 1.8,
        public: 4.0,
        changes: Changes(
          director: 0.0,
          govt: 0.0,
          institute: -0.67,
          foreign: 0.0,
          public: 0.67,
        ),
        sharesCount: Changes(
          director: 1215270020,
          govt: 0,
          institute: 56712601,
          foreign: 24305400,
          public: 54012001,
        ),
        sharesCr: Changes(
          director: 121.53,
          govt: 0,
          institute: 5.67,
          foreign: 2.43,
          public: 5.4,
        ),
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

      // Default: classic view with fixed data accuracy, smart units, shared EPS/NOCFPS table & shareholding bar.
      expect(find.text('Open'), findsOneWidget);
      // On standard 390px phone, 5 items (Open, High, Low, YCP, Vol) sit on row 1
      // and the 6th item (52W High) wraps to row 2.
      final openTop = tester.getTopLeft(find.text('Open')).dy;
      final volTop = tester.getTopLeft(find.text('Vol')).dy;
      final high52Top = tester.getTopLeft(find.text('52W High')).dy;
      expect(volTop, openTop);
      expect(high52Top, greaterThan(openTop));
      expect(find.text('Circuit Low'), findsOneWidget);
      expect(find.text('Circuit High'), findsOneWidget);
      expect(find.text('39.42 Cr'), findsOneWidget); // smartMarketFormat Value
      expect(find.text('EPS & CASH FLOW (BDT)'), findsOneWidget);
      expect(find.byKey(const Key('quote_eps_nocfps_table')), findsOneWidget);
      expect(find.text("Ann '25"), findsOneWidget);
      expect(find.text("Q1 '26"), findsOneWidget);
      expect(find.text("Div Yield '25"), findsOneWidget);
      expect(find.text('11.20'), findsOneWidget);
      expect(find.text('21.45'), findsOneWidget); // real epsTtm
      expect(find.text('7.45'), findsOneWidget); // real nocfps.q1
      expect(find.text('15% C, 5% S'), findsOneWidget);
      expect(find.text('4.12%'), findsOneWidget); // no '% csh'
      expect(find.text('+1.66'), findsOneWidget); // EPS Ann YoY diff
      expect(find.text('-6.36'), findsOneWidget); // NOCFPS Ann YoY diff
      expect(find.text('▼0.67%'), findsOneWidget); // Institute monthly shift
      expect(find.text('▲0.67%'), findsOneWidget); // Public monthly shift
      expect(find.text('31 Oct 2026'), findsOneWidget); // formatted as_on_date
      expect(find.textContaining('5.67 Cr'), findsOneWidget); // shares_cr
      expect(find.textContaining('5,67,12,601 shares'), findsOneWidget); // shares_count
      expect(find.text('Total Shares'), findsOneWidget);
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

  testWidgets('flags NOCFPS fiscal year tag when it differs from EPS year', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final ctx = await setup(tester);
    ctx.home.company = CompaniesModel(
      symbol: 'MATINSPINN',
      fundamentals: Fundamentals(
        epsTtm: 6.36,
        eps: Eps(ann: 6.36, annYear: 2026),
        nocfps: Eps(
          ann: 5.31,
          annYear: 2025,
          details: Details(ann: Ann(diff: -6.36, val: 5.31, year: 2025)),
        ),
      ),
    );
    ctx.show.value = true;
    await tester.pump();

    expect(find.text("Ann '26"), findsOneWidget);
    expect(find.textContaining("-6.36 '25"), findsOneWidget);
    expect(tester.takeException(), isNull);

    Get.delete<HomeController>(force: true);
    Get.delete<WebSocketService>(force: true);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets(
    'RelatedItemWatchlist renders Trending Similar cards with accurate % change, LTP, PUBLIC dedup, and no 320px @ 1.5x overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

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
      final slot = ValueNotifier<Widget?>(null);
      addTearDown(slot.dispose);
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<Widget?>(
              valueListenable: slot,
              builder: (_, child, _) => child ?? const SizedBox(),
            ),
          ),
        ),
      );
      final home = Get.put<HomeController>(HomeController(homeRepository: repo));

      const selected = MarketModel(
        orderBook: 101,
        shortName: 'MATINSPINN',
        sector: 'Textile',
        instrumentType: 'EQ',
      );
      const peerPublic = MarketModel(
        orderBook: 202,
        shortName: 'DOREENPWR',
        sector: ' textile ', // case-insensitive + trimmed match
        instrumentType: 'EQ',
        marketType: 'PUBLIC',
        last: 57.10,
        reference: 58.10, // -1.00 BDT = -1.72%
        chg: -1.00,
        volume: 50000,
      );
      const peerBlockDuplicate = MarketModel(
        orderBook: 203,
        shortName: 'DOREENPWR',
        sector: 'Textile',
        instrumentType: 'EQ',
        marketType: 'BLOCK',
        last: 60.00,
        reference: 58.00,
        volume: 999999,
      );
      const peerUp = MarketModel(
        orderBook: 204,
        shortName: 'BEXGSUKUK',
        sector: 'Textile',
        instrumentType: 'EQ',
        marketType: 'PUBLIC',
        last: 86.00,
        reference: 85.00, // +1.00 BDT = +1.18%
        chg: 1.00,
        volume: 80000,
      );

      home.marketData = selected;
      final related = home.getRelatedAssets(selected, [
        selected,
        peerBlockDuplicate,
        peerPublic,
        peerUp,
      ]);

      // Must deduplicate by symbol preferring PUBLIC over BLOCK, sorted by volume.
      expect(related.map((e) => e.orderBook).toList(), [204, 202]);

      slot.value = RelatedItemWatchlist(
        relatedMarketList: related,
        controller: home,
      );
      await tester.pump();

      expect(find.text('Trending Similar'), findsOneWidget);
      expect(find.text('Textile'), findsOneWidget);
      expect(find.text('BEXGSUKUK'), findsOneWidget);
      expect(find.text('+1.18%'), findsOneWidget); // real %, NOT +1.00%
      expect(find.text('DOREENPWR'), findsOneWidget);
      expect(find.text('-1.72%'), findsOneWidget); // real %, NOT -1.00%
      expect(find.textContaining('LTP: 86.00'), findsOneWidget);
      expect(find.textContaining('LTP: 57.10'), findsOneWidget);
      expect(tester.takeException(), isNull);

      Get.delete<HomeController>(force: true);
      Get.delete<WebSocketService>(force: true);
      await tester.pump(const Duration(seconds: 6));
    },
  );

  testWidgets(
    'tapping Details fav icon while logged out shows login required dialog',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final ctx = await setup(tester);
      ctx.show.value = true;
      await tester.pump();

      await tester.tap(find.byKey(const Key('quote_fav_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('favourite_watchlist_sheet')), findsNothing);
      expect(find.text('You must login first !'), findsOneWidget);
      expect(tester.takeException(), isNull);

      Get.back();
      await tester.pumpAndSettle();
      Get.delete<HomeController>(force: true);
      Get.delete<WebSocketService>(force: true);
      await tester.pump(const Duration(seconds: 6));
    },
  );

  testWidgets(
    'tapping Details fav icon while logged in opens pro Add to Watchlist sheet',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final ctx = await setup(tester);
      ctx.show.value = true;
      await tester.pump();
      // Save token after HomeController.onReady so reloadHome() doesn't run
      // unstubbed network calls on _FakeHomeRepository.
      await StorageService.save(StorageConstants.token, 'test-token');
      ctx.home.favCatList.addAll([
        FavouriteModel(id: 10, name: 'Blue Chips'),
        FavouriteModel(id: 20, name: 'Swing Trades'),
      ]);

      await tester.tap(find.byKey(const Key('quote_fav_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('favourite_watchlist_sheet')), findsOneWidget);
      expect(find.text('Add to Watchlist'), findsOneWidget);
      expect(find.text('Blue Chips'), findsOneWidget);
      expect(find.text('Swing Trades'), findsOneWidget);

      // Select the second watchlist
      await tester.tap(find.byKey(const ValueKey('fav_cat_20')));
      await tester.pump();
      expect(ctx.home.selectFavCatId, 20);

      // Tap "+ New List" inside Add to Watchlist sheet -> opens Create New Watchlist sheet
      await tester.tap(find.byKey(const Key('favourite_new_watchlist_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('create_watchlist_sheet')), findsOneWidget);
      expect(find.text('Create New Watchlist'), findsOneWidget);
      expect(
        find.byKey(const Key('create_watchlist_name_field')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      Get.back();
      await tester.pumpAndSettle();
      Get.back();
      await tester.pumpAndSettle();
      Get.delete<HomeController>(force: true);
      Get.delete<WebSocketService>(force: true);
      await tester.pump(const Duration(seconds: 6));
    },
  );

  testWidgets(
    'Details header formats 2-decimal activePrice and real percentageChange even when server sends d = 0',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final ctx = await setup(tester);
      // Simulate CSE tick where server leaves `d == 0` even after `last` moved.
      ctx.home.marketData = const MarketModel(
        orderBook: 'CSE_101',
        shortName: 'GP',
        fullName: 'Grameenphone Ltd.',
        reference: 312.0,
        last: 315.4,
        d: 0.0,
        vwap: 314.25,
      );
      ctx.show.value = true;
      await tester.pump();

      final richTexts = tester
          .widgetList<RichText>(find.byType(RichText))
          .map((w) => w.text.toPlainText())
          .join('\n');
      expect(richTexts, contains('315.40'));
      expect(richTexts, contains('(1.09%)'));
      expect(richTexts, contains('Avg: 314.25'));
      expect(tester.takeException(), isNull);

      Get.delete<HomeController>(force: true);
      Get.delete<WebSocketService>(force: true);
      await tester.pump(const Duration(seconds: 6));
    },
  );

  testWidgets(
    'Pro card Live Order Book pressure bar updates live on market_depth ticks without marketList rebuild',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final ctx = await setup(tester);
      // Zero buyPending/sellPending forces fallback to shownMarket.buys/sells.
      ctx.home.marketData = const MarketModel(
        orderBook: 101,
        shortName: 'GP',
        fullName: 'Grameenphone Ltd.',
        reference: 312.0,
        last: 315.4,
        buyPending: 0,
        sellPending: 0,
      );
      ctx.home.buys = [MarketDepthModel(p: 315.0, q: 750)];
      ctx.home.sells = [MarketDepthModel(p: 315.5, q: 250)];
      ctx.home.toggleDetailedStatsView();
      ctx.show.value = true;
      await tester.pump();

      expect(find.text('Buyers 75%'), findsOneWidget);
      expect(find.text('Sellers 25%'), findsOneWidget);

      // Push a live market_depth tick only (no 'marketList' update).
      ctx.home.buys = [MarketDepthModel(p: 315.0, q: 200)];
      ctx.home.sells = [MarketDepthModel(p: 315.5, q: 800)];
      ctx.home.update(['market_depth']);
      await tester.pump();

      expect(find.text('Buyers 20%'), findsOneWidget);
      expect(find.text('Sellers 80%'), findsOneWidget);
      expect(tester.takeException(), isNull);

      Get.delete<HomeController>(force: true);
      Get.delete<WebSocketService>(force: true);
      await tester.pump(const Duration(seconds: 6));
    },
  );

  testWidgets(
    'tapping Details fav icon when already favourited does NOT open Add to Watchlist bottom sheet',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final ctx = await setup(tester);
      ctx.show.value = true;
      await tester.pump();
      await StorageService.save(StorageConstants.token, 'test-token');

      ctx.home.favCatList.addAll([
        FavouriteModel(id: 10, name: 'Blue Chips'),
        FavouriteModel(id: 20, name: 'Swing Trades'),
      ]);
      ctx.home.favAllMarketData = [
        FavMarketResponse(
          id: 999,
          ticker: 'GP',
          group: 'PUBLIC',
          oderBook: '${ctx.home.marketData.orderBook}',
          tableId: 10,
        ),
      ];
      ctx.home.update(['fav_status']);
      await tester.pump();

      await tester.tap(find.byKey(const Key('quote_fav_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('favourite_watchlist_sheet')), findsNothing);
      expect(tester.takeException(), isNull);

      Get.delete<HomeController>(force: true);
      Get.delete<WebSocketService>(force: true);
      await tester.pump(const Duration(seconds: 6));
    },
  );
}
