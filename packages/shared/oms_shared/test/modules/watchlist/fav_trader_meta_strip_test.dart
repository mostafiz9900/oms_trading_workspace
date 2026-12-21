import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/modules/watchlist/data/fav_target_note_store.dart';
import 'package:oms_shared/app/modules/watchlist/views/local_widgets/fav_trader_meta_strip.dart';

import '../../helpers/fake_storage.dart';

void main() {
  setUpAll(initTestStorage);

  setUp(() async {
    await clearTestStorage();
    FavTargetNoteStore.resetCache();
  });

  const gpDse = MarketModel(
    orderBook: 101,
    shortName: 'GP',
    isinCode: 'BD0001GP0001',
    reference: 300.0,
    last: 330.0, // Upper circuit hit
    dh: 330.0,
    dl: 270.0,
  );
  const gpCse = MarketModel(
    orderBook: 'CSE_7',
    shortName: 'GP',
    isinCode: 'BD000-1GP0001',
    reference: 300.0,
    last: 305.0,
    dh: 330.0,
    dl: 270.0,
  );

  group('FavTargetNoteStore', () {
    test('persists by normalized ISIN across DSE & CSE and clears cleanly', () async {
      await FavTargetNoteStore.save(
        gpDse,
        const FavTargetNote(
          buyBelow: 308.0,
          sellAbove: 330.0,
          note: 'Watch Q3 EPS',
        ),
      );

      // Force reload from storage to verify persistence.
      FavTargetNoteStore.resetCache();
      final loaded = FavTargetNoteStore.forMarket(gpCse);
      expect(loaded, isNotNull);
      expect(loaded!.buyBelow, 308.0);
      expect(loaded.sellAbove, 330.0);
      expect(loaded.note, 'Watch Q3 EPS');
      expect(loaded.isBuyZoneHit(305.0), isTrue);
      expect(loaded.isSellTargetHit(330.0), isTrue);

      await FavTargetNoteStore.remove(gpDse);
      FavTargetNoteStore.resetCache();
      expect(FavTargetNoteStore.forMarket(gpCse), isNull);
    });
  });

  group('FavTraderMetaStrip & Target/Note bottom sheet', () {
    testWidgets(
      'displays Pos, UC, Target Hit, and note; opens sheet to save & clear',
      (tester) async {
        FavTargetNote? note = const FavTargetNote(
          buyBelow: 295.0,
          sellAbove: 325.0,
          note: 'Take profit',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => FavTraderMetaStrip(
                  market: gpDse,
                  saleableQty: 500,
                  targetNote: note,
                  onEditTarget: () async {
                    final changed = await showFavTargetNoteSheet(
                      context,
                      market: gpDse,
                      initial: note,
                    );
                    if (changed) {
                      setState(() {
                        note = FavTargetNoteStore.forMarket(gpDse);
                      });
                    }
                  },
                ),
              ),
            ),
          ),
        );

        expect(find.text('Pos: 500'), findsOneWidget);
        expect(find.text('UC'), findsOneWidget);
        expect(find.text('Target ≥ 325.00'), findsOneWidget);
        expect(find.text('Take profit'), findsOneWidget);

        // Open edit sheet, update Buy Zone & Note, save.
        await tester.tap(find.byKey(FavTraderMetaStrip.targetButtonKey(101)));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('fav_target_note_sheet')), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('fav_target_buy_field')),
          '335.00',
        );
        await tester.enterText(
          find.byKey(const Key('fav_target_sell_field')),
          '',
        );
        await tester.enterText(
          find.byKey(const Key('fav_target_note_field')),
          'Accumulate',
        );
        await tester.tap(find.byKey(const Key('fav_target_save_button')));
        await tester.pumpAndSettle();

        expect(find.text('Buy Zone ≤ 335.00'), findsOneWidget);
        expect(find.text('Accumulate'), findsOneWidget);

        // Reopen and clear.
        await tester.tap(find.byKey(FavTraderMetaStrip.targetButtonKey(101)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('fav_target_clear_button')));
        await tester.pumpAndSettle();

        expect(find.text('+ Target'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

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
            body: FavTraderMetaStrip(
              market: gpDse,
              saleableQty: 125000,
              targetNote: const FavTargetNote(
                buyBelow: 310.0,
                sellAbove: 345.0,
                note: 'Long personal note for narrow display check',
              ),
              onEditTarget: () {},
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'pre-fills Buy Zone with LTP and Target Sell with LTP + 10% by default when no plan is saved',
      (tester) async {
        const stock = MarketModel(
          orderBook: 205,
          shortName: 'BRACBANK',
          isinCode: 'BD0001BRAC01',
          reference: 50.0,
          last: 100.0,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => FavTraderMetaStrip(
                  market: stock,
                  saleableQty: 0,
                  targetNote: null,
                  onEditTarget: () => showFavTargetNoteSheet(
                    context,
                    market: stock,
                    initial: null,
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(FavTraderMetaStrip.targetButtonKey(205)));
        await tester.pumpAndSettle();

        final buyField = tester.widget<TextField>(
          find.byKey(const Key('fav_target_buy_field')),
        );
        final sellField = tester.widget<TextField>(
          find.byKey(const Key('fav_target_sell_field')),
        );
        expect(buyField.controller?.text, '100.00');
        expect(sellField.controller?.text, '110.00');
        expect(tester.takeException(), isNull);
      },
    );
  });
}
