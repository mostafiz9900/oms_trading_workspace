import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/modules/watchlist/data/fav_target_alert_service.dart';
import 'package:oms_shared/app/modules/watchlist/data/fav_target_note_store.dart';
import 'package:oms_shared/app/modules/watchlist/views/local_widgets/fav_target_alerts_sheet.dart';

import '../../helpers/fake_storage.dart';

void main() {
  setUpAll(initTestStorage);

  late List<({int id, String title, String body, String? payload})> sent;
  late List<FavTriggeredAlert> banners;

  setUp(() async {
    await clearTestStorage();
    FavTargetNoteStore.resetCache();
    FavTargetAlertService.resetForTesting();
    sent = [];
    banners = [];
    FavTargetAlertService.dispatcher = ({
      required int id,
      required String title,
      required String body,
      String? payload,
    }) async {
      sent.add((id: id, title: title, body: body, payload: payload));
    };
    FavTargetAlertService.permissionChecker = () async => true;
    FavTargetAlertService.statusChecker = () async => true;
    FavTargetAlertService.inAppBannerHandler = banners.add;
  });

  tearDown(() {
    FavTargetAlertService.resetForTesting();
    FavTargetNoteStore.resetCache();
  });

  const gpDse = MarketModel(
    orderBook: 101,
    shortName: 'GP',
    isinCode: 'BD0001GP0001',
    group: 'PUBLIC',
    reference: 310.0,
    last: 310.0,
  );

  const gpCse = MarketModel(
    orderBook: 'CSE_7',
    shortName: 'GP',
    isinCode: 'BD000-1GP0001',
    group: 'PUBLIC',
    reference: 310.0,
    last: 310.0,
  );

  group('FavTargetAlertService', () {
    test(
      'fires once on Buy Zone hit, suppresses duplicate ticks, re-arms after rebound, and ignores BLOCK books',
      () async {
        await FavTargetNoteStore.save(
          gpDse,
          const FavTargetNote(
            buyBelow: 300.0,
            sellAbove: 330.0,
            note: 'Good support',
          ),
        );

        // Above Buy Zone -> no alert.
        FavTargetAlertService.evaluateQuotes(
          [gpDse.copyWith(last: 305.0)],
          exchange: 'DSE',
        );
        expect(sent, isEmpty);

        // BLOCK order book at 295 -> ignored.
        FavTargetAlertService.evaluateQuotes(
          [gpDse.copyWith(group: 'BLOCK', last: 295.0)],
          exchange: 'DSE',
        );
        expect(sent, isEmpty);

        // PUBLIC hits Buy Zone (298 <= 300) -> fires ONCE (OS + in-app banner).
        FavTargetAlertService.evaluateQuotes(
          [gpDse.copyWith(last: 298.0)],
          exchange: 'DSE',
        );
        expect(sent, hasLength(1));
        expect(banners, hasLength(1));
        expect(sent.first.title, 'GP Buy Zone Hit');
        expect(sent.first.body, contains('298.00'));
        expect(sent.first.body, contains('Good support'));
        expect(sent.first.payload, 'fav_target:DSE:GP:101');
        expect(FavTargetAlertService.unreadCount.value, 1);

        // Subsequent 500ms ticks while still in Buy Zone -> NO spam!
        FavTargetAlertService.evaluateQuotes(
          [gpDse.copyWith(last: 297.5)],
          exchange: 'DSE',
        );
        expect(sent, hasLength(1));

        // Rebound > 0.5% above 300 (302.0) on DSE -> re-arms!
        FavTargetAlertService.evaluateQuotes(
          [gpDse.copyWith(last: 302.0)],
          exchange: 'DSE',
        );
        FavTargetAlertService.evaluateQuotes(
          [gpDse.copyWith(last: 299.0)],
          exchange: 'DSE',
        );
        expect(sent, hasLength(2));

        // CSE quote for same ISIN hits Target Sell (332 >= 330) -> fires CSE Target Sell!
        FavTargetAlertService.evaluateQuotes(
          [gpCse.copyWith(last: 332.0)],
          exchange: 'CSE',
        );
        expect(sent, hasLength(3));
        expect(sent.last.title, 'GP Target Sell Hit');
        expect(sent.last.body, contains('CSE'));
        expect(sent.last.payload, 'fav_target:CSE:GP:CSE_7');
      },
    );

    test(
      'DSE and CSE price spread NEVER ping-pongs into infinite spam on dual-exchange brokers',
      () async {
        await FavTargetNoteStore.save(
          gpDse,
          const FavTargetNote(buyBelow: 300.0),
        );

        // Alternating 500ms flushes: DSE at 298 (hit), CSE at 305 (> 300*1.005).
        for (var i = 0; i < 6; i++) {
          FavTargetAlertService.evaluateQuotes(
            [gpDse.copyWith(last: 298.0)],
            exchange: 'DSE',
          );
          FavTargetAlertService.evaluateQuotes(
            [gpCse.copyWith(last: 305.0)],
            exchange: 'CSE',
          );
        }

        // Must fire ONLY ONCE for DSE, never re-armed by CSE's higher price!
        expect(sent, hasLength(1));
        expect(sent.first.body, contains('DSE'));
      },
    );

    test(
      'persists armed state & unreadCount across same-day app restart and resets next day',
      () async {
        var fakeNow = DateTime(2026, 12, 10, 10, 30);
        FavTargetAlertService.clock = () => fakeNow;

        await FavTargetNoteStore.save(
          gpDse,
          const FavTargetNote(buyBelow: 300.0),
        );

        FavTargetAlertService.evaluateQuotes(
          [gpDse.copyWith(last: 298.0)],
          exchange: 'DSE',
        );
        expect(sent, hasLength(1));
        expect(FavTargetAlertService.unreadCount.value, 1);

        // Simulate app restart on the SAME trading day.
        FavTargetAlertService.clearMemoryCacheForTesting();
        expect(FavTargetAlertService.unreadCount.value, 0);

        FavTargetAlertService.ensureLoaded();
        expect(FavTargetAlertService.unreadCount.value, 1);

        // First market snapshot after restart must NOT fire a duplicate alert!
        FavTargetAlertService.evaluateQuotes(
          [gpDse.copyWith(last: 298.0)],
          exchange: 'DSE',
        );
        expect(sent, hasLength(1));

        // Next trading day -> armed state resets cleanly and fires once.
        fakeNow = DateTime(2026, 12, 11, 10, 0);
        FavTargetAlertService.clearMemoryCacheForTesting();
        FavTargetAlertService.evaluateQuotes(
          [gpDse.copyWith(last: 298.0)],
          exchange: 'DSE',
        );
        expect(sent, hasLength(2));
      },
    );

    test(
      'editing only personal note does NOT re-fire an already-triggered Buy Zone',
      () async {
        const initial = FavTargetNote(buyBelow: 300.0, sellAbove: 330.0);
        await FavTargetNoteStore.save(gpDse, initial);

        FavTargetAlertService.evaluateQuotes(
          [gpDse.copyWith(last: 298.0)],
          exchange: 'DSE',
        );
        expect(sent, hasLength(1));

        // Edit only note text, keeping buyBelow unchanged.
        const updatedNoteOnly = FavTargetNote(
          buyBelow: 300.0,
          sellAbove: 330.0,
          note: 'Wait for Q3 report',
        );
        await FavTargetNoteStore.save(gpDse, updatedNoteOnly);
        FavTargetAlertService.onTargetSaved(
          gpDse.copyWith(last: 298.0),
          exchange: 'DSE',
          previous: initial,
          updated: updatedNoteOnly,
        );
        expect(sent, hasLength(1));

        // Actually changing buyBelow re-arms Buy Zone.
        const updatedBuy = FavTargetNote(
          buyBelow: 299.0,
          sellAbove: 330.0,
          note: 'Wait for Q3 report',
        );
        await FavTargetNoteStore.save(gpDse, updatedBuy);
        FavTargetAlertService.onTargetSaved(
          gpDse.copyWith(last: 298.0),
          exchange: 'DSE',
          previous: updatedNoteOnly,
          updated: updatedBuy,
        );
        expect(sent, hasLength(2));
      },
    );

    test(
      'sendTestNotification uses unique IDs and returns false when permission denied',
      () async {
        expect(await FavTargetAlertService.sendTestNotification(), isTrue);
        expect(await FavTargetAlertService.sendTestNotification(), isTrue);
        expect(sent, hasLength(2));
        expect(sent[0].id, isNot(sent[1].id));

        FavTargetAlertService.permissionChecker = () async => false;
        expect(await FavTargetAlertService.sendTestNotification(), isFalse);
        expect(sent, hasLength(2));
      },
    );
  });

  group('FavAlertsBellButton & FavTargetAlertsSheet', () {
    testWidgets(
      'shows unread badge, marks read on open, supports Test notification & tap-to-open',
      (tester) async {
        await FavTargetNoteStore.save(
          gpDse,
          const FavTargetNote(buyBelow: 300.0, note: 'Watch volume'),
        );
        FavTargetAlertService.evaluateQuotes(
          [gpDse.copyWith(last: 299.0)],
          exchange: 'DSE',
        );

        MarketModel? opened;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              appBar: AppBar(
                actions: [
                  Builder(
                    builder: (context) => FavAlertsBellButton(
                      onTap: () => showFavTargetAlertsSheet(
                        context,
                        availableMarkets: const [gpDse],
                        onOpenStock: (m) => opened = m,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.byKey(FavAlertsBellButton.badgeKey), findsOneWidget);
        expect(find.text('1'), findsOneWidget);

        await tester.tap(find.byKey(FavAlertsBellButton.buttonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('fav_target_alerts_sheet')), findsOneWidget);
        expect(FavTargetAlertService.unreadCount.value, 0);
        expect(find.text('Buy Zone'), findsOneWidget);
        expect(find.text('GP'), findsOneWidget);
        expect(find.text('Watch volume'), findsOneWidget);
        expect(
          find.byKey(const Key('fav_target_permission_banner')),
          findsNothing,
        );

        // Tap Test button -> dispatches a test OS notification.
        final beforeTest = sent.length;
        await tester.tap(find.byKey(const Key('fav_target_test_notif_button')));
        await tester.pumpAndSettle();
        expect(sent.length, beforeTest + 1);

        // Tap alert card -> closes sheet and opens stock details.
        await tester.tap(find.text('GP'));
        await tester.pumpAndSettle();
        expect(opened?.shortName, 'GP');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'shows permission warning banner and Settings snackbar when OS notifications are off',
      (tester) async {
        FavTargetAlertService.statusChecker = () async => false;
        FavTargetAlertService.permissionChecker = () async => false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => FavAlertsPillButton(
                  onTap: () => showFavTargetAlertsSheet(
                    context,
                    availableMarkets: const [gpDse],
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(FavAlertsPillButton.buttonKey));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('fav_target_permission_banner')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('fav_target_test_notif_button')));
        await tester.pumpAndSettle();

        expect(sent, isEmpty);
        expect(find.text('Settings'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FavAlertsPillButton restores persisted unread badge immediately on build',
      (tester) async {
        await FavTargetNoteStore.save(
          gpDse,
          const FavTargetNote(buyBelow: 300.0),
        );
        FavTargetAlertService.evaluateQuotes(
          [gpDse.copyWith(last: 298.0)],
          exchange: 'DSE',
        );

        // Simulate fresh app restart before widget mounts.
        FavTargetAlertService.clearMemoryCacheForTesting();
        expect(FavTargetAlertService.unreadCount.value, 0);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => FavAlertsPillButton(
                  onTap: () => showFavTargetAlertsSheet(
                    context,
                    availableMarkets: const [gpDse],
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.text('Alerts'), findsOneWidget);
        expect(find.byKey(FavAlertsPillButton.badgeKey), findsOneWidget);
        expect(find.text('1'), findsOneWidget);

        await tester.tap(find.byKey(FavAlertsPillButton.buttonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('fav_target_alerts_sheet')), findsOneWidget);
        expect(FavTargetAlertService.unreadCount.value, 0);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
