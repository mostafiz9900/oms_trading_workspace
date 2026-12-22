import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/values/biometric_config.dart';
import 'package:oms_shared/app/data/models/biometric_account.dart';
import 'package:oms_shared/app/data/services/biometric_key_store.dart';
import 'package:oms_shared/app/data/services/device_integrity.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/auth/controllers/biometric_controller.dart';

import '../../../helpers/fake_biometric_key_store.dart';
import '../../../helpers/fake_storage.dart';

/// Rooted / jailbroken phones and the fingerprint check before a
/// withdrawal request.
void main() {
  late FakeBiometricKeyStore store;

  setUpAll(initTestStorage);
  setUp(() async {
    await clearTestStorage();
    BiometricConfig.secureMultiAccount = true;
    await StorageService.save('biometric_v2_installed', 'true');
    store = FakeBiometricKeyStore();
  });
  tearDown(() {
    Get.reset();
    DeviceIntegrity.reset();
    BiometricConfig.secureMultiAccount = true;
  });

  /// Controller after its start-up check (local_auth has no plugin in tests,
  /// so [hardware] stands in for "biometrics enrolled").
  Future<BiometricController> start({
    bool rooted = false,
    bool hardware = true,
  }) async {
    DeviceIntegrity.reset(check: () async => rooted);
    final bio = Get.put<BiometricController>(
      BiometricController(keyStore: store, wipeOnFreshInstall: false),
      tag: 'biometric_Con',
    );
    // Let the start-up check (local_auth + integrity) finish in real time.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (hardware && !bio.deviceCompromised) bio.isAvailable = true;
    return bio;
  }

  group('device integrity', () {
    test('checked once per run, cached', () async {
      var calls = 0;
      DeviceIntegrity.reset(
        check: () async {
          calls++;
          return true;
        },
      );
      expect(await DeviceIntegrity.isCompromised(), isTrue);
      expect(await DeviceIntegrity.isCompromised(), isTrue);
      expect(calls, 1);
    });

    test('a failing check never locks the user out', () async {
      DeviceIntegrity.reset(check: () async => throw Exception('plugin'));
      expect(await DeviceIntegrity.isCompromised(), isFalse);
    });
  });

  group('rooted / jailbroken phone', () {
    test('fingerprint login is off and the button hidden', () async {
      final bio = await start(rooted: true);
      await bio.saveAccount(const BiometricAccount(boId: 'A', slot: 's'));

      expect(bio.deviceCompromised, isTrue);
      expect(bio.isAvailable, isFalse);
      expect(bio.offersSecureLogin, isFalse);
    });

    test('withdrawal is blocked on rooted / jailbroken phone (SEC-H2)', () async {
      final bio = await start(rooted: true);
      expect(await bio.confirmSensitive(reason: 'w'), isFalse);
      expect(store.prompts, isEmpty);
    });

    test('previous flow (flag off): not checked at all', () async {
      BiometricConfig.secureMultiAccount = false;
      final bio = await start(rooted: true);
      expect(bio.deviceCompromised, isFalse);
    });
  });

  group('fingerprint before a withdrawal request', () {
    test('asks once, then not again for 5 minutes', () async {
      final bio = await start();
      var clock = DateTime(2026, 11, 22, 10);
      bio.now = () => clock;

      expect(await bio.confirmSensitive(reason: 'w'), isTrue);
      expect(store.prompts, ['confirm']);

      clock = clock.add(const Duration(minutes: 4, seconds: 59));
      expect(await bio.confirmSensitive(reason: 'w'), isTrue);
      expect(store.prompts, ['confirm'], reason: 'within 5 minutes');

      clock = clock.add(const Duration(seconds: 2));
      expect(await bio.confirmSensitive(reason: 'w'), isTrue);
      expect(store.prompts, ['confirm', 'confirm'], reason: 'after 5 min');
    });

    test('cancelled: stops, and nothing is remembered', () async {
      final bio = await start();
      store.failNext = BiometricFailure.cancelled;

      expect(await bio.confirmSensitive(reason: 'w'), isFalse);
      expect(await bio.confirmSensitive(reason: 'w'), isTrue);
      expect(store.prompts, hasLength(2), reason: 'asked again');
    });

    testWidgets('lockout: stops and says why', (tester) async {
      await tester.pumpWidget(const GetMaterialApp(home: SizedBox.shrink()));
      final bio = await tester.runAsync(start);
      store.failNext = BiometricFailure.lockout;

      expect(await bio!.confirmSensitive(reason: 'w'), isFalse);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('Too many attempts'), findsOne);

      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      Get.closeAllSnackbars();
      await tester.pumpAndSettle();
    });

    test('biometrics removed meanwhile: not blocked', () async {
      final bio = await start();
      store.failNext = BiometricFailure.notEnrolled;
      expect(await bio.confirmSensitive(reason: 'w'), isTrue);
    });

    test('phone without biometrics: not asked', () async {
      final bio = await start(hardware: false);
      expect(await bio.confirmSensitive(reason: 'w'), isTrue);
      expect(store.prompts, isEmpty);
    });

    test('logout forgets the recent confirmation', () async {
      final bio = await start();
      await bio.confirmSensitive(reason: 'w');
      bio.clearSensitiveConfirm();
      await bio.confirmSensitive(reason: 'w');
      expect(store.prompts, ['confirm', 'confirm']);
    });

    test('previous flow (flag off): never asked', () async {
      BiometricConfig.secureMultiAccount = false;
      final bio = await start();
      expect(await bio.confirmSensitive(reason: 'w'), isTrue);
      expect(store.prompts, isEmpty);
    });
  });
}
