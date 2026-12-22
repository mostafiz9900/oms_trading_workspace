import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:oms_shared/app/core/values/biometric_config.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/models/biometric_account.dart';
import 'package:oms_shared/app/data/services/biometric_key_store.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/auth/controllers/biometric_controller.dart';

import '../../../helpers/fake_biometric_key_store.dart';
import '../../../helpers/fake_storage.dart';

/// Secure multi-account fingerprint login: records, keys, limits, reinstall.
void main() {
  late FakeBiometricKeyStore store;

  setUpAll(initTestStorage);
  setUp(() async {
    await clearTestStorage();
    BiometricConfig.secureMultiAccount = true;
    store = FakeBiometricKeyStore();
  });
  tearDown(Get.reset);

  BiometricController put({bool wipeOnFreshInstall = false}) =>
      Get.put<BiometricController>(
        BiometricController(
          keyStore: store,
          wipeOnFreshInstall: wipeOnFreshInstall,
        ),
        tag: 'biometric_Con',
      );

  Future<BiometricAccount> enable(
    BiometricController bio,
    String boId, {
    String? email,
    int? lastUsedAt,
  }) async {
    final slot = await bio.storeKey('key-$boId', reason: 'test');
    final account = BiometricAccount(
      boId: boId,
      slot: slot,
      email: email,
      lastUsedAt: lastUsedAt,
    );
    await bio.saveAccount(account);
    return account;
  }

  group('BiometricAccount', () {
    test('label masks the BO id to its last 4 digits', () {
      expect(
        const BiometricAccount(boId: '1201950000004321', slot: 's').label,
        'BO ••••4321',
      );
      expect(const BiometricAccount(boId: '42', slot: 's').label, 'BO 42');
    });

    test('json round trip; broken records are skipped', () {
      const a = BiometricAccount(
        boId: '1',
        slot: 's',
        email: 'a@x.com',
        lastUsedAt: 5,
      );
      final back = BiometricAccount.fromJson(a.toJson())!;
      expect(
        [back.boId, back.slot, back.email, back.lastUsedAt],
        ['1', 's', 'a@x.com', 5],
      );
      expect(BiometricAccount.fromJson({'slot': 's'}), isNull);
      expect(BiometricAccount.fromJson('junk'), isNull);
    });
  });

  test('each account gets its own slot and key; one prompt each', () async {
    final bio = put();
    final a = await enable(bio, 'A');
    final b = await enable(bio, 'B');

    expect(a.slot, isNot(b.slot));
    expect(store.keys[a.slot], 'key-A');
    expect(store.keys[b.slot], 'key-B');
    expect(store.prompts, ['write', 'write']);
    expect(bio.accounts.map((x) => x.boId), unorderedEquals(['A', 'B']));
  });

  test('accounts are listed last used first', () async {
    final bio = put();
    await enable(bio, 'A', lastUsedAt: 1);
    await enable(bio, 'B', lastUsedAt: 3);
    await enable(bio, 'C', lastUsedAt: 2);

    expect(bio.accounts.map((x) => x.boId), ['B', 'C', 'A']);
    await bio.markUsed('A');
    expect(bio.accounts.first.boId, 'A');
  });

  test('re-enabling the same BO id replaces its record', () async {
    final bio = put();
    await enable(bio, 'A');
    final again = await enable(bio, 'A');

    expect(bio.accounts.single.slot, again.slot);
  });

  test('max ${BiometricConfig.maxAccounts} accounts per phone', () async {
    final bio = put();
    for (var i = 0; i < BiometricConfig.maxAccounts; i++) {
      expect(bio.hasMaxAccounts, isFalse);
      await enable(bio, 'U$i');
    }
    expect(bio.hasMaxAccounts, isTrue);
  });

  test('reading a key is one fingerprint prompt', () async {
    final bio = put();
    final a = await enable(bio, 'A');
    store.prompts.clear();

    expect(await bio.keyFor(a, reason: 'login'), 'key-A');
    expect(store.prompts, ['read']);
  });

  test(
    'key gone (fingerprints changed): null and the record removed',
    () async {
      final bio = put();
      final a = await enable(bio, 'A');
      final b = await enable(bio, 'B');
      store.keys.remove(a.slot); // what the OS does on a new enrollment

      expect(await bio.keyFor(a, reason: 'login'), isNull);
      expect(bio.accounts.map((x) => x.boId), ['B']);
      expect(await bio.keyFor(b, reason: 'login'), 'key-B');
    },
  );

  test('cancelled prompt: exception, record kept', () async {
    final bio = put();
    final a = await enable(bio, 'A');
    store.failNext = BiometricFailure.cancelled;

    await expectLater(
      bio.keyFor(a, reason: 'login'),
      throwsA(
        isA<BiometricException>().having(
          (e) => e.failure,
          'failure',
          BiometricFailure.cancelled,
        ),
      ),
    );
    expect(bio.accounts.single.boId, 'A');
  });

  test('remove one account, or by email after a password reset', () async {
    final bio = put();
    await enable(bio, 'A', email: 'a@x.com');
    await enable(bio, 'B', email: 'B@X.com');
    await enable(bio, 'C');

    await bio.removeAccount('A');
    expect(bio.accounts.map((x) => x.boId), unorderedEquals(['B', 'C']));
    await bio.removeByEmail(' b@x.com ');
    expect(bio.accounts.single.boId, 'C');
    await bio.removeByEmail(null);
    expect(bio.accounts.single.boId, 'C');
  });

  group('fingerprint login from before the update', () {
    Future<void> legacyEnabled() async {
      await StorageService.save('biometric_enabled', 'true');
      await StorageService.save(StorageConstants.deviceSecIdKey, 'old-key');
    }

    test('is offered until moved', () async {
      await legacyEnabled();
      final bio = put()..isAvailable = true;

      expect(bio.hasLegacyLogin, isTrue);
      expect(bio.legacyKey, 'old-key');
      expect(bio.offersSecureLogin, isTrue);
    });

    test('moving it removes the plain-storage key', () async {
      await legacyEnabled();
      final bio = put();
      final slot = await bio.storeKey(bio.legacyKey!, reason: 'login');

      await bio.adoptLegacy(BiometricAccount(boId: 'A', slot: slot));

      expect(bio.hasLegacyLogin, isFalse);
      expect(
        await StorageService.read(StorageConstants.deviceSecIdKey),
        isNull,
      );
      expect(store.keys[slot], 'old-key');
      expect(bio.accounts.single.boId, 'A');
    });
  });

  test('no button without hardware or without any account', () async {
    final bio = put();
    expect(bio.offersSecureLogin, isFalse); // nothing enabled
    await enable(bio, 'A');
    bio.isAvailable = false;
    expect(bio.offersSecureLogin, isFalse); // no usable biometrics
    bio.isAvailable = true;
    expect(bio.offersSecureLogin, isTrue);
  });

  group('reinstall (iOS keeps Keychain items after uninstall)', () {
    test('first run wipes old keys once', () async {
      final bio = put(wipeOnFreshInstall: true);
      await bio.storeKey('k', reason: 'test'); // waits for the wipe
      expect(store.wipes, 1);

      Get.reset();
      put(wipeOnFreshInstall: true);
      await Future<void>.delayed(Duration.zero);
      expect(store.wipes, 1, reason: 'not again on later runs');
    });

    test('Android: never wiped (Keystore dies with the app)', () async {
      final bio = put();
      await bio.storeKey('k', reason: 'test');
      expect(store.wipes, 0);
    });
  });

  test('previous flow (flag off): no secure store work at start', () async {
    BiometricConfig.secureMultiAccount = false;
    put(wipeOnFreshInstall: true);
    await Future<void>.delayed(Duration.zero);
    expect(store.wipes, 0);
    BiometricConfig.secureMultiAccount = true;
  });

  test('removing an account or email deletes its key from keystore', () async {
    final bio = put();
    final a = await enable(bio, 'A', email: 'a@example.com');
    final b = await enable(bio, 'B', email: 'b@example.com');
    final orphanSlot = await bio.storeKey('orphan', reason: 'test');
    expect(store.keys.keys, containsAll([a.slot, b.slot, orphanSlot]));

    await bio.removeAccount('A');
    expect(store.keys.containsKey(a.slot), isFalse);
    expect(store.keys.containsKey(b.slot), isTrue);

    await bio.removeByEmail('B@example.com');
    expect(store.keys.containsKey(b.slot), isFalse);

    await bio.deleteKey(orphanSlot);
    expect(store.keys, isEmpty);
  });
}
