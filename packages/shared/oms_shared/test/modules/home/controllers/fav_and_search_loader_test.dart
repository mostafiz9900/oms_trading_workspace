import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/fav_market_response.dart';
import 'package:oms_shared/app/data/models/response/favourite_model.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/global_widgets/empty_widget.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/search_watch_list/controllers/search_watch_list_controller.dart';
import 'package:oms_shared/app/modules/search_watch_list/views/search_watch_list_view.dart';
import 'package:trading_core/trading_core.dart';

import '../../../helpers/fake_socket.dart';
import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

/// A user with no favourite tables yet, or null-data responses.
class _NoTablesRepository implements HomeRepository {
  List<FavouriteModel>? tablesResponse = <FavouriteModel>[];
  bool returnNullFavMarketData = false;
  bool returnNullAllFavData = false;

  @override
  Future<ApiResponse<List<FavouriteModel>>?> getFavTables() async =>
      ApiResponse.success(tablesResponse);

  @override
  Future<ApiResponse<List<FavMarketResponse>>?> favMarketData(
    int tableId,
  ) async => ApiResponse.success(
    returnNullFavMarketData ? null : <FavMarketResponse>[],
  );

  @override
  Future<ApiResponse<List<FavMarketResponse>>?> favoriteAllMarketData() async =>
      ApiResponse.success(returnNullAllFavData ? null : <FavMarketResponse>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// HomeController without onInit / onReady (they open every socket).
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

const _gp = MarketModel(
  orderBook: 101,
  shortName: 'GP',
  filterName: 'GP',
  last: 250,
  chg: 1.5,
  d: 0.6,
);

void main() {
  late HomeController home;

  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });
  setUp(() {
    setTestNetwork('wifi');
    final repo = _NoTablesRepository();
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
  });
  tearDown(Get.reset);

  test('favourites: no tables ends the loader (no crash on .first)', () async {
    await home.getFavCategory();

    expect(home.isGetFavCat, isFalse);
    expect(home.favCatList, isEmpty);
  });

  test(
    'favourites: null API data and null category id do not throw or stall loader',
    () async {
      final repo = Get.find<HomeRepository>() as _NoTablesRepository;
      repo.tablesResponse = [FavouriteModel(id: null, name: 'Broken')];
      repo.returnNullFavMarketData = true;
      repo.returnNullAllFavData = true;

      await home.getFavCategory();
      expect(home.isGetFavCat, isFalse);
      expect(home.favCatList, hasLength(1));

      await home.getFavMarketData(1);
      expect(home.loadingFav, isFalse);
      expect(home.favMarketData, isEmpty);
      // List stays mutable for later removeWhere updates.
      expect(() => home.favMarketData.removeWhere((_) => false), returnsNormally);

      await home.getFavoriteAllMarketData();
      expect(home.favAllMarketData, isEmpty);
      expect(
        () => home.favAllMarketData.removeWhere((_) => false),
        returnsNormally,
      );
    },
  );

  group('search watch list', () {
    // Let the view's and Home's delayed timers finish inside the test.
    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      Get.delete<HomeController>(force: true);
      await tester.pump(const Duration(seconds: 2));
    }

    Future<SearchWatchListController> open(WidgetTester tester) async {
      home.marketList.add(_gp);
      final search = Get.put(SearchWatchListController());
      await tester.pumpWidget(
        const GetMaterialApp(home: SearchWatchListView()),
      );
      return search;
    }

    testWidgets('no match: empty state, not an endless spinner', (
      tester,
    ) async {
      final search = await open(tester);

      search.textController.text = 'zzz';
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(EmptyWidget), findsOne);
      await finish(tester);
    });

    testWidgets('match: the stock is listed', (tester) async {
      final search = await open(tester);

      search.textController.text = 'gp';
      await tester.pump();

      expect(find.byType(EmptyWidget), findsNothing);
      expect(search.filteredItems.single.shortName, 'GP');
      await finish(tester);
    });

    testWidgets('market list still empty: typing does not throw', (
      tester,
    ) async {
      final search = Get.put(SearchWatchListController());
      await tester.pumpWidget(
        const GetMaterialApp(home: SearchWatchListView()),
      );

      search.textController.text = 'gp';
      search.searchSector('All');
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsOne);
      await finish(tester);
    });
  });
}
