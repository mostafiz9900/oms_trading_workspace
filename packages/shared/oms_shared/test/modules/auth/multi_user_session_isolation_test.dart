import 'dart:convert';

import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/values/app_config.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/api/api_response.dart';
import 'package:oms_shared/app/data/models/response/fav_market_response.dart';
import 'package:oms_shared/app/data/models/response/favourite_model.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/order_summary_model.dart';
import 'package:oms_shared/app/data/models/response/position_response.dart';
import 'package:oms_shared/app/data/models/response/user_balance.dart';
import 'package:oms_shared/app/data/models/response/user_order.dart';
import 'package:oms_shared/app/data/models/response/user_profile.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/session_cleanup.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/auth/controllers/password_reset_controller.dart';
import 'package:oms_shared/app/modules/auth/controllers/token_controller.dart';
import 'package:oms_shared/app/modules/home/bindings/home_binding.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/orders/controllers/order_summary_controller.dart';
import 'package:oms_shared/app/modules/portfolio/controllers/position_controller.dart';
import 'package:oms_shared/app/modules/watchlist/data/fav_target_alert_service.dart';
import 'package:oms_shared/app/modules/watchlist/data/fav_target_note_store.dart';
import 'package:oms_shared/app/routes/app_routes.dart';
import 'package:oms_shared/bootstrap.dart' show providerContainer;

import '../../helpers/fake_socket.dart';
import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

class _StubHomeRepository implements HomeRepository {
  @override
  Future<ApiResponse<dynamic>> logout() async => ApiResponse.success(true);

  @override
  Future<ApiResponse<dynamic>> changePassword(
    String oldPassword,
    String password,
  ) async => ApiResponse.success('Password changed');

  @override
  Future<ApiResponse<List<FavouriteModel>>?> getFavTables() async =>
      ApiResponse.success(<FavouriteModel>[]);

  @override
  Future<ApiResponse<List<FavMarketResponse>>?> favoriteAllMarketData() async =>
      ApiResponse.success(<FavMarketResponse>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

String _makeJwt({required String sub}) {
  final exp =
      DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/
      1000;
  final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}'));
  final payload = base64Url.encode(
    utf8.encode(jsonEncode({'sub': sub, 'exp': exp})),
  );
  return '$header.$payload.sig';
}

UserProfile _makeUser({
  required int id,
  required String name,
  required String investorCode,
  required String boId,
}) {
  return UserProfile(
    id: id,
    username: investorCode.toLowerCase(),
    email: '${investorCode.toLowerCase()}@example.com',
    userDetail: UserDetail(
      investorName: name,
      investorCode: investorCode,
      boId: boId,
    ),
  );
}

void main() {
  setUpAll(initTestStorage);

  late List<FakeChannel> openedChannels;

  setUp(() async {
    await clearTestStorage();
    initTestAppConfig(exchangeMode: ExchangeMode.dseOnly);
    setTestNetwork('wifi');
    FavTargetNoteStore.resetCache();
    FavTargetAlertService.resetForTesting();
    FavTargetAlertService.dispatcher =
        ({
          required int id,
          required String title,
          required String body,
          String? payload,
        }) async {};
    FavTargetAlertService.permissionChecker = () async => true;
    FavTargetAlertService.statusChecker = () async => true;
    FavTargetAlertService.inAppBannerHandler = (_) {};
    openedChannels = [];
  });

  tearDown(() async {
    FavTargetNoteStore.resetCache();
    FavTargetAlertService.resetForTesting();
    providerContainer.invalidate(userInfoProvider);
    Get.reset();
  });

  Future<void> pumpCleanApp(WidgetTester tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        initialRoute: Routes.LOGIN,
        getPages: [
          GetPage(
            name: Routes.HOME,
            page: () {
              // Access HomeController the same way HomeView does.
              final home = Get.find<HomeController>();
              return Scaffold(
                body: GetBuilder<HomeController>(
                  builder: (_) =>
                      Text(home.userInfo.userDetail?.investorName ?? 'Guest'),
                ),
              );
            },
            bindings: [HomeBinding()],
          ),
          GetPage(
            name: Routes.LOGIN,
            page: () => const Scaffold(body: Text('Login Screen')),
          ),
        ],
      ),
    );
    // Register app-level permanent services (as DI / AppBinding do).
    Get.put<HomeRepository>(_StubHomeRepository(), permanent: true);
    Get.put<ExchangeService>(ExchangeService(), permanent: true);
    Get.put<MarketSocketService>(MarketSocketService(), permanent: true);
    Get.lazyPut<TokenController>(() => TokenController(), fenix: true);
    Get.put<WebSocketService>(
      WebSocketService(
        connector: (uri) {
          final ch = FakeChannel(uri)..open();
          openedChannels.add(ch);
          return ch;
        },
        onlineChanges: const Stream.empty(),
      ),
      permanent: true,
    );
    await tester.pump();
  }

  Future<void> drainTimers(WidgetTester tester) async {
    Get.closeAllSnackbars();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    Get.deleteAll(force: true);
    await tester.pump(const Duration(seconds: 4));
  }

  testWidgets(
    'Guest -> Login User A -> Logout -> Login User B isolates all user info, positions, orders, summary, sockets, and targets',
    (tester) async {
      // 1. Start in Guest Mode on Routes.HOME (exact real-world launch flow).
      await pumpCleanApp(tester);
      // Force HomeBinding + initial Home render after permanent services exist.
      Get.offAllNamed(Routes.HOME);
      await tester.pumpAndSettle();

      final guestHome = Get.find<HomeController>();
      expect(guestHome.userInfo.userDetail?.investorName, isNull);

      // 2. Guest taps Login -> pushes Login above Guest Home (Get.toNamed).
      Get.toNamed(Routes.LOGIN);
      await tester.pumpAndSettle();

      // 3. Log in as User A (Alice).
      final alice = _makeUser(
        id: 101,
        name: 'Alice Investor',
        investorCode: 'INV-ALICE',
        boId: 'BO-ALICE-001',
      );
      await StorageService.save(StorageConstants.token, _makeJwt(sub: 'alice'));
      await StorageService.save(StorageConstants.refreshToken, 'refresh-alice');
      await StorageService.saveMap(StorageConstants.userInfo, alice.toJson());
      SessionCleanup.prepareForNewLogin();

      Get.offAllNamed(Routes.HOME);
      await tester.pumpAndSettle();

      final aliceHome = Get.find<HomeController>();
      expect(identical(aliceHome, guestHome), isFalse);
      expect(aliceHome.userInfo.userDetail?.investorName, 'Alice Investor');
      expect(
        providerContainer.read(userInfoProvider).userDetail?.investorCode,
        'INV-ALICE',
      );

      // Populate Alice's session data across Home, Position, OrderSummary, and local targets/alerts.
      aliceHome.userBalanceData = UserBalance(
        clientCode: 'INV-ALICE',
        amount: 250000.0,
      );
      aliceHome.userOrderList = [
        UserOrder(name: 'GP', side: 'BUY', leavesQty: 100),
      ];
      aliceHome.favCatList.add(FavouriteModel(id: 1, name: 'Alice Watch'));

      final alicePos = Get.put(PositionController());
      alicePos.initializePosition();
      await tester.pump();
      alicePos.positions = PositionResponse(
        data: [
          PositionModel(
            securityCode: 'GP',
            isin: 'BD0172GP0004',
            sellablePosition: 500,
          ),
        ],
      );

      // Same pattern OrderSummaryTabWidget uses when opening the tab.
      final aliceSummary = Get.isRegistered<OrderSummaryController>()
          ? Get.find<OrderSummaryController>()
          : Get.put(OrderSummaryController());
      aliceSummary.orderSummaryData = OrderSummaryData();
      await tester.pump();

      const gp = MarketModel(
        orderBook: 101,
        shortName: 'GP',
        isinCode: 'BD0172GP0004',
        last: 300.0,
      );
      await FavTargetNoteStore.save(
        gp,
        const FavTargetNote(buyBelow: 310.0, note: 'Alice buy note'),
      );
      FavTargetAlertService.evaluateQuotes([gp], exchange: 'DSE');
      expect(FavTargetNoteStore.forMarket(gp)?.note, 'Alice buy note');
      expect(FavTargetAlertService.unreadCount.value, 1);

      expect(
        openedChannels.any((c) => c.uri.path.contains('report_position/INV-ALICE')),
        isTrue,
      );
      expect(
        openedChannels.any((c) => c.uri.path.contains('order_summary/INV-ALICE')),
        isTrue,
      );

      // 4. Alice logs out.
      await aliceHome.logout();
      await tester.pumpAndSettle();

      expect(Get.currentRoute, Routes.LOGIN);
      expect(StorageService.readSync<String>(StorageConstants.token), isNull);
      expect(StorageService.getMap(StorageConstants.userInfo), isNull);
      expect(aliceHome.userInfo.userDetail?.investorName, isNull);
      expect(aliceHome.userBalanceData, isNull);
      expect(aliceHome.userOrderList, isEmpty);
      expect(aliceHome.favCatList, isEmpty);
      expect(alicePos.positions.data, isNull);
      expect(alicePos.saleableQtyFor(gp), 0);
      expect(aliceSummary.orderSummaryData, isNull);
      expect(
        Get.find<WebSocketService>().isConnected('position_socket'),
        isFalse,
      );
      expect(
        Get.find<WebSocketService>().isConnected('order_summary_socket'),
        isFalse,
      );
      expect(
        Get.find<WebSocketService>().isConnected(AppConfig.orderConfirmSocketId),
        isFalse,
      );
      expect(
        Get.find<WebSocketService>().isConnected(AppConfig.userBalanceSocketId),
        isFalse,
      );
      expect(
        providerContainer.read(userInfoProvider).userDetail?.investorCode,
        isNull,
      );
      expect(FavTargetNoteStore.forMarket(gp), isNull);
      expect(FavTargetAlertService.unreadCount.value, 0);

      // 5. Log in as User B (Bob) immediately (even inside the 1s Home dispose window).
      openedChannels.clear();
      final bob = _makeUser(
        id: 202,
        name: 'Bob Trader',
        investorCode: 'INV-BOB',
        boId: 'BO-BOB-002',
      );
      await StorageService.save(StorageConstants.token, _makeJwt(sub: 'bob'));
      await StorageService.save(StorageConstants.refreshToken, 'refresh-bob');
      await StorageService.saveMap(StorageConstants.userInfo, bob.toJson());
      SessionCleanup.prepareForNewLogin();

      Get.offAllNamed(Routes.HOME);
      await tester.pumpAndSettle();

      final bobHome = Get.find<HomeController>();
      expect(
        identical(bobHome, aliceHome),
        isFalse,
        reason: 'User B must get a brand-new HomeController',
      );
      expect(bobHome.userInfo.userDetail?.investorName, 'Bob Trader');
      expect(bobHome.userInfo.userDetail?.investorCode, 'INV-BOB');
      expect(bobHome.userInfo.userDetail?.boId, 'BO-BOB-002');
      expect(bobHome.userBalanceData, isNull);
      expect(bobHome.userOrderList, isEmpty);
      expect(bobHome.favCatList, isEmpty);
      expect(
        providerContainer.read(userInfoProvider).userDetail?.investorName,
        'Bob Trader',
      );
      expect(FavTargetNoteStore.forMarket(gp), isNull);
      expect(FavTargetAlertService.alerts, isEmpty);

      // Position & OrderSummary for Bob must be fresh and connect ONLY to INV-BOB.
      final bobPos = Get.put(PositionController());
      expect(identical(bobPos, alicePos), isFalse);
      bobPos.initializePosition();
      final bobSummary = Get.isRegistered<OrderSummaryController>()
          ? Get.find<OrderSummaryController>()
          : Get.put(OrderSummaryController());
      expect(identical(bobSummary, aliceSummary), isFalse);
      await tester.pump();

      expect(bobPos.saleableQtyFor(gp), 0);
      expect(bobSummary.orderSummaryData, isNull);
      expect(
        openedChannels.any((c) => c.uri.path.contains('report_position/INV-BOB')),
        isTrue,
      );
      expect(
        openedChannels.any((c) => c.uri.path.contains('order_summary/INV-BOB')),
        isTrue,
      );
      expect(
        openedChannels.any((c) => c.uri.path.contains('INV-ALICE')),
        isFalse,
        reason: 'Bob must never connect to Alice sockets',
      );

      // Pump past Alice HomeController's 1s fieldsDisposeDelay and verify Bob's
      // sockets are NOT killed by Alice's delayed cleanup.
      await tester.pump(const Duration(seconds: 2));
      expect(
        Get.find<WebSocketService>().isConnected('position_socket'),
        isTrue,
        reason: 'Alice onClose delayed cleanup must never disconnect Bob sockets',
      );
      expect(
        Get.find<WebSocketService>().isConnected('order_summary_socket'),
        isTrue,
      );

      // 6. Verify Alice's own personal target note is still preserved when Alice logs back in.
      await StorageService.saveMap(StorageConstants.userInfo, alice.toJson());
      FavTargetNoteStore.onSessionChanged();
      expect(FavTargetNoteStore.forMarket(gp)?.note, 'Alice buy note');

      await drainTimers(tester);
    },
  );

  testWidgets(
    'PositionController clearForLogout cancels in-flight initializePosition so old user socket never reconnects',
    (tester) async {
      await pumpCleanApp(tester);
      Get.offAllNamed(Routes.HOME);
      await tester.pumpAndSettle();

      final alice = _makeUser(
        id: 101,
        name: 'Alice',
        investorCode: 'INV-ALICE',
        boId: 'BO-ALICE',
      );
      await StorageService.save(StorageConstants.token, _makeJwt(sub: 'alice'));

      final pos = Get.put(PositionController());
      // Start initializePosition before userInfo is available (hits the 500ms delay).
      pos.initializePosition();
      await tester.pump(const Duration(milliseconds: 100));

      // Even if userInfo lands mid-delay, logout runs before the 500ms completes.
      await StorageService.saveMap(StorageConstants.userInfo, alice.toJson());
      await SessionCleanup.clearSession();
      await tester.pump(const Duration(milliseconds: 600));

      expect(
        Get.find<WebSocketService>().isConnected('position_socket'),
        isFalse,
      );
      expect(
        openedChannels.any((c) => c.uri.path.contains('report_position/INV-ALICE')),
        isFalse,
      );

      await drainTimers(tester);
    },
  );

  testWidgets(
    'PasswordResetController.changePassword clears session storage and controllers before routing to LOGIN',
    (tester) async {
      await pumpCleanApp(tester);
      Get.offAllNamed(Routes.HOME);
      await tester.pumpAndSettle();

      final alice = _makeUser(
        id: 101,
        name: 'Alice',
        investorCode: 'INV-ALICE',
        boId: 'BO-ALICE',
      );
      await StorageService.save(StorageConstants.token, _makeJwt(sub: 'alice'));
      await StorageService.save(StorageConstants.refreshToken, 'refresh-alice');
      await StorageService.saveMap(StorageConstants.userInfo, alice.toJson());

      final home = Get.find<HomeController>()..getUserInfo();
      final pos = Get.put(PositionController())
        ..positions = PositionResponse(
          data: [PositionModel(securityCode: 'GP', sellablePosition: 200)],
        );

      final resetCon = Get.find<PasswordResetController>();
      resetCon.oldPasswordController.text = 'oldPass123';
      resetCon.passwordController.text = 'newPass123';
      await resetCon.changePassword();
      await tester.pumpAndSettle();

      expect(Get.currentRoute, Routes.LOGIN);
      expect(StorageService.readSync<String>(StorageConstants.token), isNull);
      expect(StorageService.getMap(StorageConstants.userInfo), isNull);
      expect(home.userInfo.userDetail?.investorName, isNull);
      expect(pos.positions.data, isNull);

      await drainTimers(tester);
    },
  );
}
