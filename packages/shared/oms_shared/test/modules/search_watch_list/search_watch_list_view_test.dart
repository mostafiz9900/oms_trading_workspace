import 'package:broker_config/broker_config.dart' show StockExchange;
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/market_identifier.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/search_watch_list/controllers/search_watch_list_controller.dart';
import 'package:oms_shared/app/modules/search_watch_list/views/search_watch_list_view.dart';

import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

/// Market list for the search, and what a tap asks HomeController to open.
class _RecordingHome extends Fake implements HomeController {
  _RecordingHome(this.marketList);

  @override
  List<MarketModel> marketList;

  /// Live (HomeController.live checks it).
  @override
  bool get isClosed => false;

  @override
  List<String> get filtersSectorList => const ['All'];

  int? index;
  MarketIdentifier? orderBook;
  MarketModel? selectedMarket;

  @override
  void goBottomNabBarPage(
    int index,
    MarketIdentifier orderBookId, {
    ExchangeScope sourceScope = ExchangeScope.quoteTrade,
    MarketModel? selectedMarket,
    StockExchange? targetExchange,
  }) {
    this.index = index;
    orderBook = orderBookId;
    this.selectedMarket = selectedMarket;
  }

  @override
  void onStart() {}

  @override
  void onDelete() {}
}

MarketModel _stock(String name, {MarketIdentifier? ob}) => MarketModel(
  orderBook: ob,
  shortName: name,
  filterName: name,
  shareType: 'A',
  last: 10,
  chg: 1,
  d: 0.1,
  volume: 1,
  val: 1,
  trades: 1,
);

/// A row's stock name (drawn as RichText: name + share type).
Finder _row(String name) => find.text('$name [A]', findRichText: true);

void main() {
  late _RecordingHome home;

  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });

  setUp(() {
    home = _RecordingHome([
      _stock('BEXIMCO', ob: 101),
      _stock('GHCL', ob: 202),
      _stock('NOBOOK'),
    ]);
    Get.put<HomeController>(home);
  });
  tearDown(Get.reset);

  Future<void> openSearch(WidgetTester tester) async {
    await tester.pumpWidget(
      GetMaterialApp(home: const Scaffold(body: Text('home'))),
    );
    Get.put(SearchWatchListController());
    Get.to(() => const SearchWatchListView());
    await tester.pumpAndSettle();
  }

  testWidgets('tap opens Details (tab 1) on that stock and closes search', (
    tester,
  ) async {
    await openSearch(tester);
    await tester.tap(_row('GHCL'));
    await tester.pumpAndSettle();

    expect(home.index, 1, reason: 'Details, not Market (0)');
    expect(home.orderBook, 202);
    expect(home.selectedMarket?.shortName, 'GHCL');
    expect(find.text('home'), findsOneWidget, reason: 'search closed');
  });

  testWidgets('filtered list: the tapped row is the stock opened', (
    tester,
  ) async {
    await openSearch(tester);
    await tester.enterText(find.byType(TextFormField), 'ghc');
    await tester.pumpAndSettle();
    await tester.tap(_row('GHCL'));
    await tester.pumpAndSettle();

    expect(home.orderBook, 202);
  });

  testWidgets('row without an order book id: stays, no error', (tester) async {
    await openSearch(tester);
    await tester.tap(_row('NOBOOK'));
    await tester.pumpAndSettle();

    expect(home.index, isNull);
    expect(find.text('Watch List Search'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
