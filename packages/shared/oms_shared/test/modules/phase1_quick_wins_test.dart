import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/utils/extensions/market_model_extensions.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/news_model.dart';
import 'package:oms_shared/app/data/models/response/order_alert_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/recent_search_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/global_search/controllers/global_search_controller.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/notifications/views/notification_view.dart';
import 'package:oms_shared/app/modules/order_alert/views/order_alert_view.dart';

import '../helpers/fake_socket.dart';
import '../helpers/fake_storage.dart';
import '../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(initTestStorage);
  setUp(clearTestStorage);
  tearDown(Get.reset);

  Future<HomeController> startHome(
    WidgetTester tester, {
    ThemeMode themeMode = ThemeMode.light,
    Widget Function()? buildHome,
  }) async {
    initTestAppConfig(exchangeMode: ExchangeMode.dseOnly);
    final show = ValueNotifier<bool>(false);
    await tester.pumpWidget(
      GetMaterialApp(
        themeMode: themeMode,
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        home: ValueListenableBuilder<bool>(
          valueListenable: show,
          builder: (_, ready, _) =>
              ready && buildHome != null ? buildHome() : const Scaffold(),
        ),
      ),
    );
    final repo = _FakeHomeRepository();
    Get.put<HomeRepository>(repo);
    Get.put(ExchangeService());
    Get.put(MarketSocketService());
    Get.put(CompaniesController());
    Get.put(MarketIndexController(repo));
    Get.put(RecentSearchService());
    Get.put(
      WebSocketService(
        connector: FakeChannel.new,
        onlineChanges: const Stream.empty(),
      ),
    );
    final homeCon = Get.put(HomeController(homeRepository: repo));
    show.value = true;
    await tester.pump();
    return homeCon;
  }

  Future<void> cleanupHome(WidgetTester tester) async {
    Get.delete<HomeController>(force: true);
    Get.delete<WebSocketService>(force: true);
    await tester.pump(const Duration(seconds: 6));
  }

  test('getAbsoluteChangeByDuration returns matching period absolute changes', () {
    const m = MarketModel(
      reference: 100.0,
      last: 104.0,
      ch1w: 6.5,
      ch2w: -2.0,
      ch1m: 12.25,
      ch6m: -8.5,
      ch1y: 25.0,
    );
    expect(m.getAbsoluteChangeByDuration('1D'), 4.0);
    expect(m.getAbsoluteChangeByDuration('1W'), 6.5);
    expect(m.getAbsoluteChangeByDuration('2W'), -2.0);
    expect(m.getAbsoluteChangeByDuration('1M'), 12.25);
    expect(m.getAbsoluteChangeByDuration('6M'), -8.5);
    expect(m.getAbsoluteChangeByDuration('1Y'), 25.0);
  });

  testWidgets(
    'GlobalSearchController matches fullName, sector, ISIN, and SME (SPUBLIC) stocks',
    (tester) async {
      final home = await startHome(tester);
      home.marketList.assignAll(const [
        MarketModel(
          orderBook: 101,
          shortName: 'GP',
          fullName: 'Grameenphone Ltd.',
          sector: 'Telecommunication',
          isinCode: 'BD0172GP0004',
          group: 'PUBLIC',
        ),
        MarketModel(
          orderBook: 202,
          shortName: 'NIALCO',
          fullName: 'Nialco Alloys Ltd.',
          sector: 'Engineering',
          group: 'SPUBLIC',
        ),
        MarketModel(
          orderBook: 303,
          shortName: 'GPBLOCK',
          group: 'BLOCK',
        ),
      ]);

      final searchCon = Get.put(GlobalSearchController());
      // Includes PUBLIC + SPUBLIC, excludes BLOCK
      expect(searchCon.filteredItems.map((e) => e.shortName), ['GP', 'NIALCO']);

      // Search by company full name
      searchCon.searchData('Grameen');
      expect(searchCon.filteredItems.map((e) => e.shortName), ['GP']);

      // Search by sector
      searchCon.searchData('Engineering');
      expect(searchCon.filteredItems.map((e) => e.shortName), ['NIALCO']);

      // Search by ISIN
      searchCon.searchData('BD0172GP');
      expect(searchCon.filteredItems.map((e) => e.shortName), ['GP']);

      await cleanupHome(tester);
    },
  );

  testWidgets(
    'OrderAlertView shows clean empty state when no alerts and renders alerts in dark mode',
    (tester) async {
      final home = await startHome(
        tester,
        themeMode: ThemeMode.dark,
        buildHome: OrderAlertView.new,
      );

      expect(find.text('No order alerts yet'), findsOneWidget);
      expect(tester.takeException(), isNull);

      home.orderAlertsList.add(
        OrderAlertModel(
          side: 'BUY',
          qty: 100,
          symbol: 'GP',
          clientId: 'C101',
          status: 'FILLED',
          execType: 'FILLED',
          transactTime: '2026-12-14T10:15:30',
        ),
      );
      home.update(['orderAlertsUpdate']);
      await tester.pump();

      expect(find.textContaining('BUY 100 @GP'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await cleanupHome(tester);
    },
  );

  testWidgets(
    'NotificationView filters news by search & My Watchlist without opening Details on tap',
    (tester) async {
      final home = await startHome(
        tester,
        buildHome: NotificationView.new,
      );
      const gp = MarketModel(
        orderBook: 101,
        shortName: 'GP',
        group: 'PUBLIC',
      );
      home.marketList.assignAll(const [gp]);
      home.favMarketParseList = const [gp];
      home.news.assignAll([
        NewsModel(
          ob: 101,
          tl: 'GP: Cash Dividend Declared',
          nt: 'Board recommended 120% cash dividend.',
        ),
        NewsModel(
          ob: 999,
          tl: 'MARKET: Holiday Notice',
          nt: 'Exchange closed next Sunday.',
        ),
      ]);
      home.update(['news_time_sales_socket']);
      await tester.pump();

      expect(find.text('GP: Cash Dividend Declared'), findsOneWidget);
      expect(find.text('MARKET: Holiday Notice'), findsOneWidget);
      expect(find.text('View GP'), findsNothing);
      // Body uses SelectableText so user can long-press select & copy
      expect(find.byType(SelectableText), findsNWidgets(2));
      // Tapping news title copies only the symbol/prefix before `:`
      await tester.tap(find.text('GP: Cash Dividend Declared'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Copied "GP"'), findsOneWidget);

      // Filter by My Watchlist -> only GP news shown
      await tester.tap(find.byKey(const ValueKey('news_filter_watchlist')));
      await tester.pump();
      expect(find.text('GP: Cash Dividend Declared'), findsOneWidget);
      expect(find.text('MARKET: Holiday Notice'), findsNothing);

      // Search keyword filtering
      await tester.tap(find.byKey(const ValueKey('news_filter_all')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('market_news_search_field')),
        'Holiday',
      );
      await tester.pump();
      expect(find.text('MARKET: Holiday Notice'), findsOneWidget);
      expect(find.text('GP: Cash Dividend Declared'), findsNothing);
      expect(tester.takeException(), isNull);

      await cleanupHome(tester);
    },
  );
}
