import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/news_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/watchlist/views/local_widgets/fav_watchlist_news_sheet.dart';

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

  const gp = MarketModel(orderBook: 101, shortName: 'GP', ticker: 'GP');
  const robiCse = MarketModel(
    orderBook: 'CSE_202',
    shortName: 'ROBI',
    ticker: 'ROBI',
  );

  group('FavWatchlistNewsMatcher', () {
    test('matches by orderBook (DSE & CSE), whole-word title, and body prefix without partial false positives', () {
      final news = [
        NewsModel(ob: 101, tl: 'Board Meeting Announcement', nt: 'Body 1'),
        NewsModel(ob: 202, tl: 'CSE Announcement', nt: 'Body 2'),
        NewsModel(ob: 0, tl: 'Dividend Declared by GP', nt: 'Body 3'),
        NewsModel(tl: 'Quarterly Update', nt: 'ROBI: Q3 EPS rose 15%.'),
        // Must NOT falsely match GP!
        NewsModel(tl: 'GPFINANCE: Q1 Report', nt: 'Body 4'),
        NewsModel(ob: 999, tl: 'BEXIMCO: AGM Notice', nt: 'Body 5'),
      ];

      final matched = FavWatchlistNewsMatcher.filterForItems(news, [
        gp,
        robiCse,
      ]);

      expect(matched.map((e) => e.news.tl), [
        'Board Meeting Announcement',
        'CSE Announcement',
        'Dividend Declared by GP',
        'Quarterly Update',
      ]);
      expect(matched.map((e) => e.stock.shortName), [
        'GP',
        'ROBI',
        'GP',
        'ROBI',
      ]);
    });
  });

  group('FavNewsPillButton & FavWatchlistNewsSheet', () {
    testWidgets('shows live count badge, opens filtered sheet, and fires onOpenStock', (
      tester,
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

      final ready = ValueNotifier<bool>(false);
      addTearDown(ready.dispose);
      MarketModel? openedStock;

      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: ready,
              builder: (context, isReady, _) {
                if (!isReady) return const SizedBox.shrink();
                return FavNewsPillButton(
                  favItems: const [gp, robiCse],
                  onTap: () => showFavWatchlistNewsSheet(
                    context,
                    listName: 'Blue Chips',
                    favItems: const [gp, robiCse],
                    onOpenStock: (s) => openedStock = s,
                  ),
                );
              },
            ),
          ),
        ),
      );

      final home = Get.put<HomeController>(HomeController(homeRepository: repo));
      home.news = [
        NewsModel(
          ob: 101,
          tl: 'GP: Q3 EPS Update',
          nt: 'EPS rose 12% YoY.',
          dt: DateTime(2026, 12, 10),
          t: '11:30:00',
        ),
        NewsModel(
          ob: 999,
          tl: 'OTHER: Unrelated News',
          nt: 'Should be hidden.',
          dt: DateTime(2026, 12, 10),
          t: '11:00:00',
        ),
      ];
      ready.value = true;
      await tester.pump();

      expect(find.text('News'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);

      await tester.tap(find.byKey(FavNewsPillButton.buttonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('fav_watchlist_news_sheet')), findsOneWidget);
      expect(find.text('Blue Chips News'), findsOneWidget);
      expect(find.text('GP: Q3 EPS Update'), findsOneWidget);
      expect(find.text('OTHER: Unrelated News'), findsNothing);

      // Tap stock pill inside news card -> closes sheet and opens stock.
      await tester.tap(find.text('GP'));
      await tester.pumpAndSettle();
      expect(openedStock?.shortName, 'GP');
      expect(tester.takeException(), isNull);

      Get.delete<HomeController>(force: true);
      Get.delete<WebSocketService>(force: true);
      await tester.pump(const Duration(seconds: 6));
    });
  });
}
