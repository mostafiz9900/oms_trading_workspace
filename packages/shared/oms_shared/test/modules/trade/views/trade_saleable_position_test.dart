import 'dart:convert';

import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/position_response.dart';
import 'package:oms_shared/app/data/models/response/user_balance.dart';
import 'package:oms_shared/app/data/models/response/user_profile.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/portfolio/controllers/position_controller.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_client_code_widget.dart';

import '../../../helpers/fake_socket.dart';
import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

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

  Future<({HomeController home, PositionController pos, ValueNotifier<bool> show})>
  setupControllers(WidgetTester tester) async {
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
          body: ValueListenableBuilder<bool>(
            valueListenable: show,
            builder: (_, visible, _) =>
                visible ? const TradeClientCodeWidget() : const SizedBox(),
          ),
        ),
      ),
    );
    final home = Get.put<HomeController>(HomeController(homeRepository: repo));
    home.userInfo = UserProfile(
      id: 7,
      userDetail: UserDetail(investorCode: 'INV-1001', boId: '1201234567890123'),
    );
    home.userBalanceData = UserBalance(amount: 250000.50);
    final pos = Get.put(PositionController());
    return (home: home, pos: pos, show: show);
  }

  group('PositionController.saleableQtyFor', () {
    testWidgets(
      'matches by ISIN across exchanges, falls back to securityCode, and returns 0 when unheld',
      (tester) async {
        final ctx = await setupControllers(tester);
        await tester.pump();

        ctx.pos.positions = PositionResponse(
          data: [
            PositionModel(
              id: 1,
              securityCode: 'GP',
              isin: 'BD0001GP0001',
              sellablePosition: 1250,
              totalQty: 1500,
            ),
            PositionModel(
              id: 2,
              securityCode: 'SQURPHARMA',
              isin: null,
              sellablePosition: 400,
            ),
          ],
        );

        // Matches by ISIN even if CSE ticker/shortName differs slightly.
        expect(
          ctx.pos.saleableQtyFor(
            const MarketModel(
              orderBook: 7,
              shortName: 'GP-CSE',
              isinCode: ' bd0001gp0001 ',
            ),
          ),
          1250,
        );

        // Falls back to securityCode when ISIN is absent.
        expect(
          ctx.pos.saleableQtyFor(
            const MarketModel(orderBook: 8, shortName: 'squrpharma'),
          ),
          400,
        );

        // Unheld stock returns 0.
        expect(
          ctx.pos.saleableQtyFor(
            const MarketModel(
              orderBook: 9,
              shortName: 'BRACBANK',
              isinCode: 'BD0001BRAC01',
            ),
          ),
          0,
        );

        Get.delete<PositionController>(force: true);
        Get.delete<HomeController>(force: true);
        Get.delete<WebSocketService>(force: true);
        await tester.pump(const Duration(seconds: 6));
      },
    );
  });

  group('TradeClientCodeWidget live saleable position', () {
    testWidgets(
      'shows live saleable qty below ID, updates on stock switch & socket position_update, and stays immune to 500ms tick redraws',
      (tester) async {
        final ctx = await setupControllers(tester);
        const gp = MarketModel(
          orderBook: 101,
          shortName: 'GP',
          isinCode: 'BD0001GP0001',
        );
        const brac = MarketModel(
          orderBook: 102,
          shortName: 'BRACBANK',
          isinCode: 'BD0001BRAC01',
        );
        ctx.home.marketData = gp;

        // Flush PositionController's zero-delay init timer first, then simulate
        // waiting for the initial position snapshot.
        await tester.pump();
        ctx.pos.isLoading = true;
        ctx.pos.positions = PositionResponse();

        ctx.show.value = true;
        await tester.pump();

        expect(find.text('INV-1001'), findsOneWidget);
        expect(find.text('Pos:'), findsOneWidget);
        expect(find.byKey(TradeClientCodeWidget.saleableQtyKey), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(TradeClientCodeWidget.saleableQtyKey)).data,
          '...',
        );

        // Position snapshot arrives from socket.
        ctx.pos.isLoading = false;
        ctx.pos.handleSocketResponse(
          jsonEncode({
            'message_type': 'position',
            'data': [
              {
                'id': 1,
                'security_code': 'GP',
                'isin': 'BD0001GP0001',
                'sellable_position': 1250,
                'total_qty': 1500,
              },
              {
                'id': 2,
                'security_code': 'BRACBANK',
                'isin': 'BD0001BRAC01',
                'sellable_position': 320,
                'total_qty': 320,
              },
            ],
          }),
        );
        await tester.pump();

        expect(
          tester.widget<Text>(find.byKey(TradeClientCodeWidget.saleableQtyKey)).data,
          '1,250',
        );

        // Live partial sell update via socket updates immediately.
        ctx.pos.handleSocketResponse(
          jsonEncode({
            'message_type': 'position_update',
            'data': [
              {
                'id': 1,
                'security_code': 'GP',
                'isin': 'BD0001GP0001',
                'sellable_position': 750,
                'total_qty': 1000,
              },
            ],
          }),
        );
        await tester.pump();

        expect(
          tester.widget<Text>(find.byKey(TradeClientCodeWidget.saleableQtyKey)).data,
          '750',
        );

        // Switching selected instrument updates Pos immediately.
        ctx.home.marketData = brac;
        ctx.home.update(['selectedInstrument']);
        await tester.pump();

        expect(
          tester.widget<Text>(find.byKey(TradeClientCodeWidget.saleableQtyKey)).data,
          '320',
        );

        // Unheld instrument displays 0.
        ctx.home.marketData = const MarketModel(
          orderBook: 103,
          shortName: 'ROBI',
          isinCode: 'BD0001ROBI01',
        );
        ctx.home.update(['selectedInstrument']);
        await tester.pump();

        expect(
          tester.widget<Text>(find.byKey(TradeClientCodeWidget.saleableQtyKey)).data,
          '0',
        );

        // Verify bare PositionController.update() (500ms market ticks) does NOT
        // trigger saleableUpdateId listeners.
        var saleableNotifies = 0;
        final dispose = ctx.pos.addListenerId(
          PositionController.saleableUpdateId,
          () => saleableNotifies++,
        );
        addTearDown(dispose);
        ctx.pos.update();
        expect(saleableNotifies, 0);

        Get.delete<PositionController>(force: true);
        Get.delete<HomeController>(force: true);
        Get.delete<WebSocketService>(force: true);
        await tester.pump(const Duration(seconds: 6));
      },
    );

    testWidgets(
      'handles long ID, large saleable qty, and large balance on 320px at 1.5x without overflow',
      (tester) async {
        final ctx = await setupControllers(tester);
        ctx.home.userInfo = UserProfile(
          id: 42,
          userDetail: UserDetail(investorCode: 'VERY-LONG-INVESTOR-CODE-987654'),
        );
        ctx.home.userBalanceData = UserBalance(amount: 987654321.50);
        ctx.home.marketData = const MarketModel(
          orderBook: 101,
          shortName: 'GP',
          isinCode: 'BD0001GP0001',
        );
        ctx.pos.positions = PositionResponse(
          data: [
            PositionModel(
              id: 1,
              securityCode: 'GP',
              isin: 'BD0001GP0001',
              sellablePosition: 1234567,
            ),
          ],
        );

        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        ctx.show.value = true;
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          tester.widget<Text>(find.byKey(TradeClientCodeWidget.saleableQtyKey)).data,
          '12,34,567',
        );

        Get.delete<PositionController>(force: true);
        Get.delete<HomeController>(force: true);
        Get.delete<WebSocketService>(force: true);
        await tester.pump(const Duration(seconds: 6));
      },
    );

    testWidgets(
      'parses string/double sellable_position, matches hyphenated ISIN & filterName, and updates position_update by ISIN when id is absent',
      (tester) async {
        final ctx = await setupControllers(tester);
        await tester.pump();

        ctx.pos.handleSocketResponse(
          jsonEncode({
            'message_type': 'position',
            'data': [
              {
                'id': '10',
                'security_code': 'GP',
                'isin': 'BD000-1GP0001',
                'sellable_position': '500.0',
                'total_qty': 600.0,
              },
            ],
          }),
        );

        // Matches hyphenless market ISIN and filterName fallback.
        expect(
          ctx.pos.saleableQtyFor(
            const MarketModel(
              orderBook: 'CSE_7',
              shortName: 'GP-CSE',
              isinCode: 'BD0001GP0001',
            ),
          ),
          500,
        );
        expect(
          ctx.pos.saleableQtyFor(
            const MarketModel(
              orderBook: 'CSE_7',
              shortName: 'GP-SPOT',
              filterName: 'GP',
            ),
          ),
          500,
        );

        // position_update without id updates existing ISIN row in place (no double counting).
        ctx.pos.handleSocketResponse(
          jsonEncode({
            'message_type': 'position_update',
            'data': [
              {
                'security_code': 'GP',
                'isin': 'BD0001GP0001',
                'sellable_position': 350,
              },
            ],
          }),
        );
        expect(ctx.pos.positions.data, hasLength(1));
        expect(
          ctx.pos.saleableQtyFor(
            const MarketModel(orderBook: 'CSE_7', isinCode: 'BD0001GP0001'),
          ),
          350,
        );

        Get.delete<PositionController>(force: true);
        Get.delete<HomeController>(force: true);
        Get.delete<WebSocketService>(force: true);
        await tester.pump(const Duration(seconds: 6));
      },
    );
  });
}
