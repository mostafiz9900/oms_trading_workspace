import 'package:broker_config/broker_config.dart' show StockExchange;
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/enums/app_enum.dart';
import 'package:oms_shared/app/data/models/market_identifier.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/global_widgets/common_market_logic.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';

/// Records what the Buy/Sell dialog asks HomeController to do.
class _RecordingHome extends Fake implements HomeController {
  int? index;
  MarketIdentifier? orderBook;
  ExchangeScope? sourceScope;
  MarketModel? selectedMarket;
  SideType2? side;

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
    this.sourceScope = sourceScope;
    this.selectedMarket = selectedMarket;
  }

  @override
  void setBuySellActive(SideType2 value) => side = value;

  @override
  void loadComanyDividentEPS(String shortName) {}

  // Get.put starts the controller; nothing to start in this fake.
  @override
  void onStart() {}

  @override
  void onDelete() {}
}

void main() {
  late _RecordingHome home;

  setUp(() {
    home = _RecordingHome();
    Get.put<HomeController>(home);
  });
  tearDown(Get.reset);

  Future<void> openDialog(WidgetTester tester, ExchangeScope? scope) async {
    await tester.pumpWidget(
      GetMaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => scope == null
                ? MarketDialogHelper.showBuySellDialog(
                    context: context,
                    orderBookId: 42,
                    shortName: 'ABC',
                  )
                : MarketDialogHelper.showBuySellDialog(
                    context: context,
                    orderBookId: 42,
                    shortName: 'ABC',
                    sourceScope: scope,
                  ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  // Watchlist and Top Share long-press: Trade must open on the exchange of
  // the page the stock came from, not on the last Details/Trade exchange.
  for (final scope in [
    ExchangeScope.watchlist,
    ExchangeScope.topShare,
    ExchangeScope.favorites,
  ]) {
    testWidgets('Buy from ${scope.name} opens Trade on that scope', (
      tester,
    ) async {
      await openDialog(tester, scope);
      await tester.tap(find.text('Buy'));
      await tester.pumpAndSettle();
      expect(home.index, 5);
      expect(home.orderBook, 42);
      expect(home.sourceScope, scope);
      expect(home.side, SideType2.BUY);
    });

    testWidgets('Sell from ${scope.name} opens Trade on that scope', (
      tester,
    ) async {
      await openDialog(tester, scope);
      await tester.tap(find.text('Sell'));
      await tester.pumpAndSettle();
      expect(home.index, 5);
      expect(home.sourceScope, scope);
      expect(home.side, SideType2.SELL);
    });
  }

  testWidgets('no scope given: stays on the Details/Trade exchange', (
    tester,
  ) async {
    await openDialog(tester, null);
    await tester.tap(find.text('Buy'));
    await tester.pumpAndSettle();
    expect(home.sourceScope, ExchangeScope.quoteTrade);
  });
}
