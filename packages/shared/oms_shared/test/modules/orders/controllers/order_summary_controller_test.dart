import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/models/response/user_profile.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/data/models/response/order_summary_model.dart';
import 'package:oms_shared/app/modules/orders/controllers/order_summary_controller.dart';

import '../../../helpers/fake_socket.dart';
import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// HomeController without onInit / onReady (they open every socket and
/// start timers); only its user is needed here.
class _QuietHomeController extends HomeController {
  _QuietHomeController(HomeRepository repo) : super(homeRepository: repo);

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  Future<void> onReady() async {}

  // Nothing was started (onInit skipped), so nothing to close; the real
  // onClose disposes fields onInit creates, after a delay.
  @override
  // ignore: must_call_super
  void onClose() {}
}

void main() {
  late List<FakeChannel> sockets;

  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });

  setUp(() async {
    await clearTestStorage();
    sockets = [];
  });

  tearDown(Get.reset);

  testWidgets('connects with the signed-in user\'s token and investor code', (
    tester,
  ) async {
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
    await StorageService.save(StorageConstants.token, 'user-token');
    final repo = _FakeHomeRepository();
    Get.put<HomeRepository>(repo);
    Get.put(MarketSocketService());
    Get.put(CompaniesController());
    Get.put(MarketIndexController(repo));
    Get.put(
      WebSocketService(
        connector: (uri) => (sockets..add(FakeChannel(uri))).last,
        onlineChanges: const Stream.empty(),
      ),
    );
    Get.put<HomeController>(
      _QuietHomeController(repo)
        ..userInfo = UserProfile(userDetail: UserDetail(investorCode: 'C-100')),
    );

    Get.put(OrderSummaryController());
    await tester.pump(const Duration(milliseconds: 100));

    final uri = sockets
        .singleWhere((s) => s.uri.path.contains('order_summary'))
        .uri;
    expect(uri.path, endsWith('order_summary/C-100/all/'));
    expect(uri.queryParameters['token'], 'user-token');

    // Its onClose closes its socket through WebSocketService.
    Get.delete<OrderSummaryController>(force: true);
    Get.delete<WebSocketService>(force: true);
    await tester.pump(const Duration(seconds: 2));
  });

  group('summaryCodeFor (which code goes in the socket path)', () {
    test('investor login: its own investor code, never the trader code', () {
      expect(
        OrderSummaryController.summaryCodeFor(
          UserDetail(investorCode: '00007', traderCode: 'BENTRDR001'),
        ),
        '00007',
        reason: 'else the investor sees every client of its trader',
      );
    });

    test('trader login (no investor code): the trader code', () {
      expect(
        OrderSummaryController.summaryCodeFor(
          UserDetail(traderCode: 'BENTRDR001'),
        ),
        'BENTRDR001',
      );
      expect(
        OrderSummaryController.summaryCodeFor(
          UserDetail(investorCode: ' ', traderCode: 'BENTRDR001'),
        ),
        'BENTRDR001',
      );
    });

    test('neither code: null (no socket, login error shown)', () {
      expect(OrderSummaryController.summaryCodeFor(null), isNull);
      expect(OrderSummaryController.summaryCodeFor(UserDetail()), isNull);
    });
  });

  test('the UAT order_summary message parses into the model', () {
    // Shape of the first message from order_summary/BENTRDR001/all/ (UAT,
    // 2026-12-06), one client row and one summary row kept.
    const message =
        '{"message_type": "order_summary", "message": "Successfully connected", '
        '"data": {"client_orders": [{"client_code": "00007", "symbol": "GHCL", '
        '"buy_exec_qty": 0, "sell_exec_qty": 2, "buy_exec_val": 0, '
        '"sell_exec_val": 80.4, "buy_avg_px": 0.0, "sell_avg_px": 40.2, '
        '"net_exec_val": 80.4, "unique_key": "28e5113d63a0", '
        '"unique_name": "00007_GHCL"}], "summary": [{"side": "TOTAL", '
        '"orders": 2, "quantity": 4, "exec_val": 160.8, "filled": 18.18}]}, '
        '"table_id": "all"}';
    final model = orderSummaryModelFromJson(message);
    final row = model.data!.clientOrders!.single;
    expect(row.clientCode, '00007');
    expect(row.sellExecQty, 2);
    expect(row.buyExecVal, 0.0);
    expect(row.sellAvgPx, 40.2);
    final total = model.data!.summary!.single;
    expect(total.side, 'TOTAL');
    expect(total.quantity, 4);
    expect(total.filled, 18.18);
    expect(model.tableId, 'all');
  });
}
