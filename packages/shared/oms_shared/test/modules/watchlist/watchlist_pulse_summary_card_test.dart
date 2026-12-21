import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/modules/watchlist/views/local_widgets/watchlist_pulse_summary_card.dart';

void main() {
  const gp = MarketModel(
    orderBook: 101,
    shortName: 'GP',
    reference: 300.0,
    last: 309.0, // +3.00%
  );
  const brac = MarketModel(
    orderBook: 102,
    shortName: 'BRACBANK',
    reference: 50.0,
    last: 50.5, // +1.00%
  );
  const robi = MarketModel(
    orderBook: 103,
    shortName: 'ROBI',
    reference: 25.0,
    last: 24.5, // -2.00%
  );
  const flat = MarketModel(
    orderBook: 104,
    shortName: 'SQURPHARMA',
    reference: 200.0,
    last: 200.0, // 0.00%
  );

  group('WatchlistPulseStats', () {
    test('computes breadth counts, average % change, top gainer & top loser', () {
      final stats = WatchlistPulseStats.fromItems([gp, brac, robi, flat]);
      expect(stats.total, 4);
      expect(stats.gainers, 2);
      expect(stats.losers, 1);
      expect(stats.unchanged, 1);
      expect(stats.avgChangePct, closeTo(0.5, 0.001)); // (3 + 1 - 2 + 0) / 4
      expect(stats.topGainer?.shortName, 'GP');
      expect(stats.topLoser?.shortName, 'ROBI');
    });

    test('handles empty list safely', () {
      final stats = WatchlistPulseStats.fromItems(const []);
      expect(stats.total, 0);
      expect(stats.avgChangePct, 0.0);
      expect(stats.topGainer, isNull);
      expect(stats.topLoser, isNull);
    });
  });

  group('WatchlistPulseSummaryCard', () {
    testWidgets('renders breadth, avg badge, and fires onItemTap for Top/Low pills', (
      tester,
    ) async {
      MarketModel? tapped;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WatchlistPulseSummaryCard(
              items: const [gp, brac, robi, flat],
              onItemTap: (item) => tapped = item,
            ),
          ),
        ),
      );

      expect(find.byKey(WatchlistPulseSummaryCard.cardKey), findsOneWidget);
      expect(find.text('▲2'), findsOneWidget);
      expect(find.text('▼1'), findsOneWidget);
      expect(find.text('•1'), findsOneWidget);
      expect(find.text('4 stocks'), findsOneWidget);
      expect(find.text('Avg +0.50%'), findsOneWidget);
      expect(find.text('GP'), findsOneWidget);
      expect(find.text('+3.00%'), findsOneWidget);
      expect(find.text('ROBI'), findsOneWidget);
      expect(find.text('-2.00%'), findsOneWidget);

      await tester.tap(find.byKey(WatchlistPulseSummaryCard.topGainerKey));
      expect(tapped?.shortName, 'GP');

      await tester.tap(find.byKey(WatchlistPulseSummaryCard.topLoserKey));
      expect(tapped?.shortName, 'ROBI');
      expect(tester.takeException(), isNull);
    });

    testWidgets('fits narrow 320px width at 1.5x text scale without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: WatchlistPulseSummaryCard(
              items: [
                MarketModel(
                  orderBook: 1,
                  shortName: 'VERY_LONG_SYMBOL_NAME',
                  reference: 100.0,
                  last: 109.9,
                ),
                MarketModel(
                  orderBook: 2,
                  shortName: 'ANOTHER_LONG_TICKER',
                  reference: 100.0,
                  last: 90.1,
                ),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });
}
