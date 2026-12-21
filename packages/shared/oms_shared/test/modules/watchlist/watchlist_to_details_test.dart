import 'dart:async';

import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/companies_model.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/cse_market_service.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/quote/views/local_widgets/quote_top_details_section.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubCompaniesController extends CompaniesController {
  final List<String> requestedSymbols = [];
  final Map<String, Completer<CompaniesModel?>> completers = {};

  @override
  Future<CompaniesModel?> getCompanies(String symbol) {
    requestedSymbols.add(symbol);
    final completer = completers[symbol];
    if (completer != null) return completer.future;
    return Future.value(CompaniesModel(symbol: symbol, companyName: symbol));
  }
}

void main() {
  setUpAll(initTestStorage);
  setUp(clearTestStorage);
  tearDown(() {
    Get.reset();
    initTestAppConfig();
  });

  group('CompaniesModel defensive JSON parsing', () {
    test('parses string numbers, commas, empty strings, N/A, and bad types safely', () {
      final model = CompaniesModel.fromJson({
        'company_name': 'Grameenphone Ltd.',
        'symbol': 'GP',
        'growth': {'eps': '12.5%', 'revenue': '', 'nav': 'N/A', 'pe': 4.2},
        'fundamentals': {
          'ann_year': '2025',
          'auth_cap': 5000000000.5,
          'cash_dividend': '125.50',
          'category': 'A',
          'div_year': '',
          'div_yield': '4.85%',
          'dividend': '12.5',
          'eps_ttm': 'N/A',
          'eps_year': '2025',
          'face_value': '10.0',
          'last_agm': '2025-05-01',
          'market_cap': '40,500.25',
          'nav': '45.20',
          'paid_up_cap': '1,350.30',
          'pe_audited': '11.2',
          'pe_trailing': '-',
          'pe_ttm': '10.8',
          'stock_dividend': '',
          'ttl_share': '1350300022',
          'eps': {
            'ann': '24.5',
            'ann_year': 2025,
            'q1': '6.1',
            'q2': 'N/A',
            'q3': '',
            'details': {
              'ann': {'diff': '1.25', 'val': '24.5', 'year': '2025'},
              'q1': '', // invalid nested object type must not crash
            },
          },
          'nocfps': [], // invalid nested object type must not crash
          'years': {'ann': '2025', 'dividend': 'N/A'},
        },
        'share_holding': {
          'as_on_date': '2025-11-30',
          'director': '90.0',
          'foreign': '1.25',
          'govt': '',
          'institute': '6.5',
          'public': '2.25',
          'changes': {
            'director': '0.0',
            'foreign': '-0.15',
            'govt': 'N/A',
            'institute': '0.10',
            'public': '0.05',
          },
          'shares_count': {
            'director': '1,215,270,000',
            'public': '30,381,750',
          },
          'shares_cr': {'director': '121.53', 'public': '3.04'},
        },
      });

      expect(model.symbol, 'GP');
      expect(model.growth?['eps'], 12.5);
      expect(model.growth?['revenue'], isNull);
      expect(model.growth?['nav'], isNull);
      expect(model.growth?['pe'], 4.2);
      expect(model.fundamentals?.authCap, 5000000001);
      expect(model.fundamentals?.divYield, 4.85);
      expect(model.fundamentals?.epsTtm, isNull);
      expect(model.fundamentals?.marketCap, 40500.25);
      expect(model.fundamentals?.nav, 45.2);
      expect(model.fundamentals?.paidUpCap, 1350.3);
      expect(model.fundamentals?.peTrailing, isNull);
      expect(model.fundamentals?.eps?.ann, 24.5);
      expect(model.fundamentals?.eps?.q2, isNull);
      expect(model.fundamentals?.eps?.details?.q1, isNull);
      expect(model.fundamentals?.nocfps, isNull);
      expect(model.shareHolding?.director, 90.0);
      expect(model.shareHolding?.govt, isNull);
      expect(model.shareHolding?.changes?.foreign, -0.15);
      expect(model.shareHolding?.sharesCount?.director, 1215270000.0);
    });
  });

  group('WatchList to Details navigation across exchange modes', () {
    Future<({HomeController home, _StubCompaniesController companies})> start(
      WidgetTester tester,
      ExchangeMode mode, {
      ValueNotifier<Widget>? bodySlot,
    }) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
      Get.reset();
      initTestAppConfig(
        exchangeMode: mode,
        extra: const {'OMS_CSE_SOCKET_MARKET_URL': 'wss://cse.test/market'},
      );
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: bodySlot == null
                ? const SizedBox.shrink()
                : ValueListenableBuilder<Widget>(
                    valueListenable: bodySlot,
                    builder: (_, child, _) => child,
                  ),
          ),
        ),
      );
      final repo = _FakeHomeRepository();
      Get.put<HomeRepository>(repo);
      Get.put(ExchangeService());
      Get.put(MarketSocketService());
      final companies = Get.put<CompaniesController>(_StubCompaniesController())
          as _StubCompaniesController;
      Get.put(MarketIndexController(repo));
      Get.put(
        WebSocketService(
          connector: FakeChannel.new,
          onlineChanges: const Stream.empty(),
        ),
      );
      if (mode == ExchangeMode.dseAndCse) {
        Get.put<CseMarketService>(CseMarketService());
      }
      final home = Get.put<HomeController>(HomeController(homeRepository: repo));
      await tester.pump();
      return (home: home, companies: companies);
    }

    Future<void> finish(WidgetTester tester) async {
      Get.delete<HomeController>(force: true);
      Get.delete<WebSocketService>(force: true);
      await tester.pump(const Duration(seconds: 6));
    }

    testWidgets(
      'dseAndCse: tapping CSE watchlist stock while Details is on DSE opens CSE Details cleanly',
      (tester) async {
        final ctx = await start(tester, ExchangeMode.dseAndCse);
        final home = ctx.home;
        final exchange = Get.find<ExchangeService>();

        // Details was showing DSE GP, WatchList is switched to CSE.
        home.marketData = const MarketModel(
          orderBook: 101,
          shortName: 'GP',
          isinCode: 'BD0001GP0001',
          group: 'PUBLIC',
        );
        home.currentIndex = 2;
        exchange.select(StockExchange.cse, scope: ExchangeScope.watchlist);
        await tester.pump();

        const cseStock = MarketModel(
          orderBook: 'CSE_202',
          shortName: 'BEXIMCO',
          fullName: 'Beximco Ltd',
          isinCode: 'BD0001BX0001',
          group: 'PUBLIC',
          last: 115.5,
        );

        home.goBottomNabBarPage(
          1,
          cseStock.orderBook!,
          sourceScope: ExchangeScope.watchlist,
          selectedMarket: cseStock,
        );
        await tester.pump();

        expect(home.currentIndex, 1, reason: 'must switch to Details tab');
        expect(
          ExchangeService.currentFor(ExchangeScope.quoteTrade),
          StockExchange.cse,
        );
        expect(home.marketData.orderBook, 'CSE_202');
        expect(home.marketData.shortName, 'BEXIMCO');
        expect(ctx.companies.requestedSymbols, ['BEXIMCO']);

        await finish(tester);
      },
    );

    testWidgets(
      'rapidly selecting Stock A then Stock B ignores stale Stock A company response',
      (tester) async {
        final ctx = await start(tester, ExchangeMode.dseOnly);
        final home = ctx.home;
        final completerA = Completer<CompaniesModel?>();
        final completerB = Completer<CompaniesModel?>();
        ctx.companies.completers['GP'] = completerA;
        ctx.companies.completers['SQURPHARMA'] = completerB;

        const stockA = MarketModel(orderBook: 101, shortName: 'GP');
        const stockB = MarketModel(orderBook: 102, shortName: 'SQURPHARMA');

        home.goBottomNabBarPage(
          1,
          stockA.orderBook!,
          sourceScope: ExchangeScope.watchlist,
          selectedMarket: stockA,
        );
        await tester.pump();

        home.goBottomNabBarPage(
          1,
          stockB.orderBook!,
          sourceScope: ExchangeScope.watchlist,
          selectedMarket: stockB,
        );
        await tester.pump();

        // Stock B completes first, Stock A completes late.
        completerB.complete(
          CompaniesModel(symbol: 'SQURPHARMA', companyName: 'Square Pharma'),
        );
        await tester.pump();
        expect(home.company?.symbol, 'SQURPHARMA');

        completerA.complete(
          CompaniesModel(symbol: 'GP', companyName: 'Grameenphone'),
        );
        await tester.pump();
        expect(
          home.company?.symbol,
          'SQURPHARMA',
          reason: 'stale Stock A response must not overwrite Stock B',
        );

        await finish(tester);
      },
    );

    testWidgets('cseOnly: tapping watchlist stock opens Details immediately', (
      tester,
    ) async {
      final ctx = await start(tester, ExchangeMode.cseOnly);
      final home = ctx.home;
      home.currentIndex = 2;

      const cseStock = MarketModel(
        orderBook: 55,
        shortName: 'ROBI',
        fullName: 'Robi Axiata',
        last: 28.5,
      );

      home.goBottomNabBarPage(
        1,
        cseStock.orderBook!,
        sourceScope: ExchangeScope.watchlist,
        selectedMarket: cseStock,
      );
      await tester.pump();

      expect(home.currentIndex, 1);
      expect(home.marketData.orderBook, 55);
      expect(home.marketData.shortName, 'ROBI');
      expect(ctx.companies.requestedSymbols, ['ROBI']);

      await finish(tester);
    });

    testWidgets(
      'switching stock clears stale fundamentals, shows inline loader, and handles null fundamentals without crashing',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(600, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final bodySlot = ValueNotifier<Widget>(const SizedBox.shrink());
        addTearDown(bodySlot.dispose);
        final ctx = await start(
          tester,
          ExchangeMode.dseOnly,
          bodySlot: bodySlot,
        );
        final home = ctx.home;
        final completerB = Completer<CompaniesModel?>();
        ctx.companies.completers['BEXIMCO'] = completerB;

        // Previously viewing GP with populated company fundamentals.
        home.marketData = const MarketModel(orderBook: 101, shortName: 'GP');
        home.company = CompaniesModel(
          symbol: 'GP',
          companyName: 'Grameenphone',
          fundamentals: Fundamentals(
            peTtm: 11.2,
            lastAgm: '2025-05-01',
            recordDate: '2025-04-01',
          ),
        );
        bodySlot.value = SingleChildScrollView(
          child: GetBuilder<HomeController>(
            id: 'marketList',
            builder: (con) => QuoteTopDetailsSection(homeCon: con),
          ),
        );
        await tester.pump();
        expect(find.text('11.20'), findsOneWidget);

        // Tap BEXIMCO while API is slow/pending.
        const beximco = MarketModel(
          orderBook: 202,
          shortName: 'BEXIMCO',
          fullName: 'Beximco Ltd',
          last: 115.0,
        );
        home.goBottomNabBarPage(
          1,
          beximco.orderBook!,
          sourceScope: ExchangeScope.watchlist,
          selectedMarket: beximco,
        );
        await tester.pump();

        // Stale GP fundamentals are cleared immediately and inline loader shows.
        expect(home.company, isNull);
        expect(home.isCompanyLoading, isTrue);
        expect(find.text('11.20'), findsNothing);
        expect(find.byKey(const Key('company_fundamentals_loader')), findsOneWidget);

        // Complete with company where fundamentals == null (previously crashed on fundamentals!).
        completerB.complete(
          CompaniesModel(
            symbol: 'BEXIMCO',
            companyName: 'Beximco Ltd',
            fundamentals: null,
          ),
        );
        await tester.pump();

        expect(home.isCompanyLoading, isFalse);
        expect(find.byKey(const Key('company_fundamentals_loader')), findsNothing);
        expect(tester.takeException(), isNull);

        await finish(tester);
      },
    );
  });
}
