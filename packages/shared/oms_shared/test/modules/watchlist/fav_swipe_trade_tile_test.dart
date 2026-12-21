import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/modules/watchlist/views/local_widgets/fav_swipe_trade_tile.dart';

void main() {
  testWidgets(
    'swiping right past threshold triggers onBuy, swiping left triggers onSell, and item springs back cleanly',
    (tester) async {
      var buyCount = 0;
      var sellCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                FavSwipeTradeTile(
                  itemKey: const ValueKey('fav_swipe_gp'),
                  symbol: 'GP',
                  onBuy: () => buyCount++,
                  onSell: () => sellCount++,
                  child: const ListTile(title: Text('GP Row')),
                ),
              ],
            ),
          ),
        ),
      );

      // Small drag below threshold -> neither Buy nor Sell triggers.
      await tester.drag(find.text('GP Row'), const Offset(30, 0));
      await tester.pumpAndSettle();
      expect(buyCount, 0);
      expect(sellCount, 0);

      // Swipe right past threshold -> Quick Buy + springs back cleanly.
      await tester.drag(find.text('GP Row'), const Offset(110, 0));
      await tester.pumpAndSettle();
      expect(buyCount, 1);
      expect(sellCount, 0);
      expect(find.text('GP Row'), findsOneWidget);
      expect(find.text('BUY'), findsNothing, reason: 'snapped back to idle');

      // Swipe left past threshold -> Quick Sell + springs back cleanly.
      await tester.drag(find.text('GP Row'), const Offset(-110, 0));
      await tester.pumpAndSettle();
      expect(buyCount, 1);
      expect(sellCount, 1);
      expect(find.text('GP Row'), findsOneWidget);
      expect(find.text('SELL'), findsNothing, reason: 'snapped back to idle');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'survives mid-drag live tick rebuilds and itemKey reassignment without crashing or sticking',
    (tester) async {
      var buyCount = 0;
      final tick = ValueNotifier<int>(0);
      final itemKey = ValueNotifier<Key>(const ValueKey('ob_101'));
      addTearDown(tick.dispose);
      addTearDown(itemKey.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<Key>(
              valueListenable: itemKey,
              builder: (_, key, _) => ValueListenableBuilder<int>(
                valueListenable: tick,
                builder: (_, t, _) => FavSwipeTradeTile(
                  itemKey: key,
                  symbol: 'GP',
                  onBuy: () => buyCount++,
                  onSell: () {},
                  child: ListTile(title: Text('GP Tick $t')),
                ),
              ),
            ),
          ),
        ),
      );

      // Start dragging right to 85px and hold.
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('GP Tick 0')),
      );
      await gesture.moveBy(const Offset(85, 0));
      await tester.pump();
      expect(find.text('BUY'), findsOneWidget);

      // Simulate 500ms live tick rebuild mid-drag -> stays smooth & never crashes.
      tick.value = 1;
      await tester.pump();
      expect(find.text('GP Tick 1'), findsOneWidget);
      expect(find.text('BUY'), findsOneWidget);

      // Simulate sort changing row's itemKey mid-drag -> resets cleanly to idle!
      itemKey.value = const ValueKey('ob_202');
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(buyCount, 0, reason: 'recycled row must not fire wrong stock');
      expect(find.text('BUY'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
