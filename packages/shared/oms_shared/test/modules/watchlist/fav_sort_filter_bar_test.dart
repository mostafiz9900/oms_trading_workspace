import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/modules/watchlist/views/local_widgets/fav_sort_filter_bar.dart';

void main() {
  const gp = MarketModel(
    orderBook: 101,
    shortName: 'GP',
    reference: 300.0,
    last: 329.5, // +9.83%, near upper circuit 330.0
    dh: 330.0,
    dl: 270.0,
    volume: 100000,
    val: 32000000.0,
  );
  const brac = MarketModel(
    orderBook: 102,
    shortName: 'BRACBANK',
    reference: 50.0,
    last: 51.0, // +2.00%, mid-range
    dh: 55.0,
    dl: 45.0,
    volume: 500000,
    val: 25500000.0,
  );
  const robi = MarketModel(
    orderBook: 103,
    shortName: 'ROBI',
    reference: 25.0,
    last: 22.6, // -9.60%, near lower circuit 22.5
    dh: 27.5,
    dl: 22.5,
    volume: 800000,
    val: 18080000.0,
  );
  const flat = MarketModel(
    orderBook: 104,
    shortName: 'SQURPHARMA',
    reference: 200.0,
    last: 200.0, // 0.00%
    dh: 220.0,
    dl: 180.0,
    volume: 50000,
    val: 10000000.0,
  );

  final all = [gp, brac, robi, flat];

  group('FavListQuery', () {
    test('detects upper and lower near-circuit stocks accurately', () {
      expect(FavListQuery.isNearCircuit(gp), isTrue);
      expect(FavListQuery.isNearCircuit(robi), isTrue);
      expect(FavListQuery.isNearCircuit(brac), isFalse);
      expect(FavListQuery.isNearCircuit(flat), isFalse);
      expect(
        FavListQuery.isNearCircuit(const MarketModel(last: 100.0)),
        isFalse,
      );
    });

    test('counts and filters by all smart filters', () {
      bool isHeld(MarketModel m) => m.shortName == 'GP' || m.shortName == 'ROBI';
      bool isTargetHit(MarketModel m) => m.shortName == 'GP';
      final counts = FavListQuery.countByFilter(
        all,
        isHeld: isHeld,
        isTargetHit: isTargetHit,
      );
      expect(counts[FavFilter.all], 4);
      expect(counts[FavFilter.gainers], 2);
      expect(counts[FavFilter.losers], 1);
      expect(counts[FavFilter.nearCircuit], 2);
      expect(counts[FavFilter.targetHit], 1);
      expect(counts[FavFilter.held], 2);

      expect(
        FavListQuery.apply(
          all,
          filter: FavFilter.gainers,
          sortField: FavSortField.defaultOrder,
          ascending: true,
        ).map((m) => m.shortName),
        ['GP', 'BRACBANK'],
      );
      expect(
        FavListQuery.apply(
          all,
          filter: FavFilter.losers,
          sortField: FavSortField.defaultOrder,
          ascending: true,
        ).map((m) => m.shortName),
        ['ROBI'],
      );
      expect(
        FavListQuery.apply(
          all,
          filter: FavFilter.nearCircuit,
          sortField: FavSortField.defaultOrder,
          ascending: true,
        ).map((m) => m.shortName),
        ['GP', 'ROBI'],
      );
      expect(
        FavListQuery.apply(
          all,
          filter: FavFilter.targetHit,
          sortField: FavSortField.defaultOrder,
          ascending: true,
          isTargetHit: isTargetHit,
        ).map((m) => m.shortName),
        ['GP'],
      );
      expect(
        FavListQuery.apply(
          all,
          filter: FavFilter.held,
          sortField: FavSortField.defaultOrder,
          ascending: true,
          isHeld: isHeld,
        ).map((m) => m.shortName),
        ['GP', 'ROBI'],
      );
    });

    test('sorts by name, % change, LTP, volume, and trade value', () {
      expect(
        FavListQuery.apply(
          all,
          filter: FavFilter.all,
          sortField: FavSortField.name,
          ascending: true,
        ).map((m) => m.shortName),
        ['BRACBANK', 'GP', 'ROBI', 'SQURPHARMA'],
      );
      expect(
        FavListQuery.apply(
          all,
          filter: FavFilter.all,
          sortField: FavSortField.changePct,
          ascending: false,
        ).map((m) => m.shortName),
        ['GP', 'BRACBANK', 'SQURPHARMA', 'ROBI'],
      );
      expect(
        FavListQuery.apply(
          all,
          filter: FavFilter.all,
          sortField: FavSortField.ltp,
          ascending: false,
        ).map((m) => m.shortName),
        ['GP', 'SQURPHARMA', 'BRACBANK', 'ROBI'],
      );
      expect(
        FavListQuery.apply(
          all,
          filter: FavFilter.all,
          sortField: FavSortField.volume,
          ascending: false,
        ).map((m) => m.shortName),
        ['ROBI', 'BRACBANK', 'GP', 'SQURPHARMA'],
      );
      expect(
        FavListQuery.apply(
          all,
          filter: FavFilter.all,
          sortField: FavSortField.value,
          ascending: false,
        ).map((m) => m.shortName),
        ['GP', 'BRACBANK', 'ROBI', 'SQURPHARMA'],
      );
    });
  });

  group('FavSortControls & FavSmartFilterBar widgets', () {
    testWidgets('updates sort field, toggles direction, and selects filter chips', (
      tester,
    ) async {
      var sortField = FavSortField.defaultOrder;
      var ascending = true;
      var activeFilter = FavFilter.all;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FavSortControls(
                    sortField: sortField,
                    ascending: ascending,
                    onSortFieldChanged: (f) => setState(() {
                      sortField = f;
                      ascending = f.defaultAscending;
                    }),
                    onToggleDirection: () =>
                        setState(() => ascending = !ascending),
                  ),
                  const SizedBox(height: 8),
                  FavSmartFilterBar(
                    activeFilter: activeFilter,
                    counts: const {
                      FavFilter.all: 4,
                      FavFilter.gainers: 2,
                      FavFilter.losers: 1,
                      FavFilter.nearCircuit: 2,
                      FavFilter.held: 1,
                    },
                    onFilterSelected: (f) => setState(() => activeFilter = f),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Direction toggle hidden until a sort field is chosen.
      expect(find.byKey(FavSortControls.sortDirectionKey), findsNothing);

      // Open sort menu and select % Chg.
      await tester.tap(find.byKey(FavSortControls.sortMenuKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('fav_sort_changePct')));
      await tester.pumpAndSettle();

      expect(sortField, FavSortField.changePct);
      expect(ascending, isFalse);
      expect(find.byKey(FavSortControls.sortDirectionKey), findsOneWidget);

      // Toggle direction -> ascending.
      await tester.tap(find.byKey(FavSortControls.sortDirectionKey));
      await tester.pump();
      expect(ascending, isTrue);

      // Tap Near Circuit chip.
      await tester.tap(find.byKey(FavSmartFilterBar.chipKey(FavFilter.nearCircuit)));
      await tester.pump();
      expect(activeFilter, FavFilter.nearCircuit);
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
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                FavSortControls(
                  sortField: FavSortField.changePct,
                  ascending: false,
                  onSortFieldChanged: (_) {},
                  onToggleDirection: () {},
                ),
                const SizedBox(height: 8),
                FavSmartFilterBar(
                  activeFilter: FavFilter.nearCircuit,
                  counts: const {
                    FavFilter.all: 12,
                    FavFilter.gainers: 7,
                    FavFilter.losers: 3,
                    FavFilter.nearCircuit: 2,
                    FavFilter.held: 4,
                  },
                  onFilterSelected: (_) {},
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
