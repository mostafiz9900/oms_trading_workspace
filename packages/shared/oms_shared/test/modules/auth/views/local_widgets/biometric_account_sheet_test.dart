import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/values/biometric_config.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/models/biometric_account.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/auth/controllers/biometric_controller.dart';
import 'package:oms_shared/app/modules/auth/views/local_widgets/biometric_account_sheet.dart';

import '../../../../helpers/fake_biometric_key_store.dart';
import '../../../../helpers/fake_storage.dart';

/// "Log in as": masked BO ids, pick one, remove one from this phone.
void main() {
  late BiometricController bio;
  BiometricAccountChoice? picked;

  setUpAll(initTestStorage);
  setUp(() async {
    await clearTestStorage();
    BiometricConfig.secureMultiAccount = true;
    await StorageService.save('biometric_v2_installed', 'true');
    picked = null;
    bio = Get.put<BiometricController>(
      BiometricController(
        keyStore: FakeBiometricKeyStore(),
        wipeOnFreshInstall: false,
      ),
      tag: 'biometric_Con',
    );
    await bio.saveAccount(
      const BiometricAccount(
        boId: '1201950000001111',
        slot: 'a',
        lastUsedAt: 2,
      ),
    );
    await bio.saveAccount(
      const BiometricAccount(
        boId: '1201950000002222',
        slot: 'b',
        lastUsedAt: 1,
      ),
    );
  });
  tearDown(Get.reset);

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (_) => TextButton(
              onPressed: () async =>
                  picked = await BiometricAccountSheet.show(),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('lists masked BO ids, last used first; tap picks one', (
    tester,
  ) async {
    await open(tester);

    expect(find.text('Log in as'), findsOne);
    final first = tester.getTopLeft(find.text('BO ••••1111')).dy;
    final second = tester.getTopLeft(find.text('BO ••••2222')).dy;
    expect(first, lessThan(second));
    expect(find.textContaining('1201950000'), findsNothing, reason: 'masked');

    await tester.tap(find.text('BO ••••2222'));
    await tester.pumpAndSettle();

    expect(picked?.account?.boId, '1201950000002222');
  });

  testWidgets('remove asks first, then only that account goes', (tester) async {
    await open(tester);

    await tester.tap(find.byKey(const ValueKey('bio_remove_1201950000001111')));
    await tester.pumpAndSettle();
    expect(find.text('Remove fingerprint login?'), findsOne);

    await tester.tap(find.byKey(const ValueKey('bio_remove_confirm')));
    await tester.pumpAndSettle();

    expect(bio.accounts.map((a) => a.boId), ['1201950000002222']);
    expect(find.text('BO ••••1111'), findsNothing);
    expect(find.text('BO ••••2222'), findsOne);
  });

  testWidgets('remove cancelled: nothing changes', (tester) async {
    await open(tester);

    await tester.tap(find.byKey(const ValueKey('bio_remove_1201950000001111')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(bio.accounts, hasLength(2));
  });

  testWidgets('login from before the update is offered too', (tester) async {
    await StorageService.save('biometric_enabled', 'true');
    await StorageService.save(StorageConstants.deviceSecIdKey, 'old-key');
    await open(tester);

    await tester.tap(find.byKey(const ValueKey('bio_account_legacy')));
    await tester.pumpAndSettle();

    expect(picked, isNotNull);
    expect(picked!.account, isNull, reason: 'null = the previous login');
  });
}
