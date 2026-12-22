import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';

import '../../helpers/fake_storage.dart';

void main() {
  late FakeSecureValueStore secure;

  setUpAll(initTestStorage);

  setUp(() async {
    await clearTestStorage();
    secure = StorageService.secureStore as FakeSecureValueStore;
    secure.failWrites = false;
  });

  test('tokens go to the secure store, not the plain file', () async {
    await StorageService.save(StorageConstants.token, 'access');
    await StorageService.save(StorageConstants.refreshToken, 'refresh');

    expect(secure.values[StorageConstants.token], 'access');
    expect(secure.values[StorageConstants.refreshToken], 'refresh');
    expect(GetStorage().read(StorageConstants.token), isNull);
    expect(GetStorage().read(StorageConstants.refreshToken), isNull);
    expect(await StorageService.read(StorageConstants.token), 'access');
    expect(StorageService.readSync<String>(StorageConstants.token), 'access');
  });

  test('other keys still use GetStorage', () async {
    await StorageService.save(StorageConstants.isDarkMode, true);
    expect(GetStorage().read(StorageConstants.isDarkMode), isTrue);
    expect(secure.values, isEmpty);
  });

  test('remove then save keeps the new token', () async {
    await StorageService.save(StorageConstants.token, 'old');
    StorageService.remove(StorageConstants.token);
    await StorageService.save(StorageConstants.token, 'new');
    expect(secure.values[StorageConstants.token], 'new');
  });

  test('remove clears memory and the secure store', () async {
    await StorageService.save(StorageConstants.token, 'access');
    StorageService.remove(StorageConstants.token);
    expect(await StorageService.read(StorageConstants.token), isNull);
    await StorageService.save(StorageConstants.isDarkMode, false); // flush
    await Future<void>.delayed(Duration.zero);
    expect(secure.values.containsKey(StorageConstants.token), isFalse);
  });

  test('saving null removes the token', () async {
    await StorageService.save(StorageConstants.token, 'access');
    await StorageService.save(StorageConstants.token, null);
    expect(await StorageService.read(StorageConstants.token), isNull);
  });

  test('upgrade: plain tokens move to the secure store', () async {
    await GetStorage().write(StorageConstants.token, 'legacy-access');
    await GetStorage().write(StorageConstants.refreshToken, 'legacy-refresh');

    await StorageService.initSecure();

    expect(await StorageService.read(StorageConstants.token), 'legacy-access');
    expect(secure.values[StorageConstants.refreshToken], 'legacy-refresh');
    expect(GetStorage().read(StorageConstants.token), isNull);
    expect(GetStorage().read(StorageConstants.refreshToken), isNull);
  });

  test('upgrade: a failed secure write keeps the plain copy', () async {
    await GetStorage().write(StorageConstants.token, 'legacy-access');
    secure.failWrites = true;

    await StorageService.initSecure();

    expect(await StorageService.read(StorageConstants.token), 'legacy-access');
    expect(GetStorage().read(StorageConstants.token), 'legacy-access');
  });

  test('fresh install drops tokens left in the Keychain', () async {
    secure.values[StorageConstants.token] = 'from-old-install';

    await StorageService.initSecure();

    expect(await StorageService.read(StorageConstants.token), isNull);
    expect(secure.values, isEmpty);
  });

  test('later starts load tokens from the secure store', () async {
    await StorageService.initSecure(); // first run marks the install
    secure.values[StorageConstants.token] = 'stored';
    StorageService.resetSecureCache();

    await StorageService.initSecure();

    expect(await StorageService.read(StorageConstants.token), 'stored');
  });

  group('userInfo never holds the session tokens (OWASP C-1)', () {
    // What the login API returns and auth_controller saves.
    Map<String, dynamic> loginProfile() => {
      'id': 42,
      'username': 'client1',
      'email': 'client@house.test',
      'token': {'access': 'jwt-access', 'refresh': 'jwt-refresh'},
      'user_detail': {'bo_id': '1201234567890123'},
    };

    Map<String, dynamic> secureProfile() =>
        jsonDecode(secure.values[StorageConstants.userInfo]!)
            as Map<String, dynamic>;

    test('saveMap(userInfo) drops token, keeps the profile', () async {
      final profile = loginProfile();

      await StorageService.saveMap(StorageConstants.userInfo, profile);

      final stored = secureProfile();
      expect(stored.containsKey('token'), isFalse);
      expect(stored['username'], 'client1');
      expect(stored['user_detail'], {'bo_id': '1201234567890123'});
      expect(StorageService.getMap(StorageConstants.userInfo)!['id'], 42);
      expect(
        StorageService.getMap(StorageConstants.userInfo)!.containsKey('token'),
        isFalse,
      );
      expect(
        profile.containsKey('token'),
        isTrue,
        reason: 'caller map untouched',
      );
    });

    test('other maps are saved as given', () async {
      await StorageService.saveMap('other', {'token': 'kept'});
      expect(GetStorage().read('other'), {'token': 'kept'});
    });

    test('upgrade: token copy in an existing userInfo is removed', () async {
      await GetStorage().write(StorageConstants.userInfo, loginProfile());
      await GetStorage().write(StorageConstants.token, 'jwt-access');

      await StorageService.initSecure();

      expect(secureProfile().containsKey('token'), isFalse);
      expect(secureProfile()['email'], 'client@house.test');
      expect(
        await StorageService.read(StorageConstants.token),
        'jwt-access',
        reason: 'session kept (from the secure store)',
      );
    });
  });

  group('userInfo lives in the secure store (OWASP M-1)', () {
    const profile = {
      'id': 7,
      'email': 'a@house.test',
      'user_detail': {'bo_id': '1201'},
    };

    test('login: profile in the secure store, not in the plain file', () async {
      await StorageService.saveMap(StorageConstants.userInfo, profile);

      expect(GetStorage().read(StorageConstants.userInfo), isNull);
      expect(jsonDecode(secure.values[StorageConstants.userInfo]!), profile);
      expect(StorageService.getMap(StorageConstants.userInfo), profile);
      expect(await StorageService.read(StorageConstants.userInfo), profile);
    });

    test(
      'upgrade: a plain profile moves to the secure store, still readable',
      () async {
        await GetStorage().write(StorageConstants.userInfo, profile);

        await StorageService.initSecure();

        expect(GetStorage().read(StorageConstants.userInfo), isNull);
        expect(jsonDecode(secure.values[StorageConstants.userInfo]!), profile);
        expect(StorageService.getMap(StorageConstants.userInfo), profile);
      },
    );

    test('later starts load the profile from the secure store', () async {
      await StorageService.initSecure(); // app start, then login
      await StorageService.saveMap(StorageConstants.userInfo, profile);
      StorageService.resetSecureCache(); // app restart

      await StorageService.initSecure();

      expect(StorageService.getMap(StorageConstants.userInfo), profile);
    });

    test('fresh install drops a profile left in the Keychain', () async {
      secure.values[StorageConstants.userInfo] = jsonEncode(profile);

      await StorageService.initSecure();

      expect(StorageService.getMap(StorageConstants.userInfo), isNull);
      expect(secure.values, isEmpty);
    });

    test(
      'secure write fails: profile stays in memory and never falls back to plain file (SEC-M2)',
      () async {
        secure.failWrites = true;

        await StorageService.saveMap(StorageConstants.userInfo, {
          ...profile,
          'token': {'access': 'jwt'},
        });

        expect(StorageService.getMap(StorageConstants.userInfo), profile);
        expect(GetStorage().read(StorageConstants.userInfo), isNull);

        StorageService.resetSecureCache(); // app restart
        await StorageService.initSecure();
        expect(StorageService.getMap(StorageConstants.userInfo), isNull);
        expect(GetStorage().read(StorageConstants.userInfo), isNull);
      },
    );

    test(
      'deviceSecIdKey and legacy biometric_accounts_v2 list migrate to secure store (SEC-M2)',
      () async {
        final legacyAccounts = [
          {'bo_id': '1201950000004321', 'slot': 'bio_1', 'email': 'a@x.com'},
        ];
        await GetStorage().write(StorageConstants.deviceSecIdKey, 'bio-secret');
        await GetStorage().write(
          StorageConstants.biometricAccountsKey,
          legacyAccounts,
        );

        await StorageService.initSecure();

        expect(
          GetStorage().read(StorageConstants.deviceSecIdKey),
          isNull,
          reason: 'legacy key removed from plain file',
        );
        expect(
          GetStorage().read(StorageConstants.biometricAccountsKey),
          isNull,
          reason: 'legacy accounts list removed from plain file',
        );
        expect(
          secure.values[StorageConstants.deviceSecIdKey],
          'bio-secret',
        );
        expect(
          jsonDecode(secure.values[StorageConstants.biometricAccountsKey]!),
          legacyAccounts,
        );
        expect(
          StorageService.readSync<String>(StorageConstants.deviceSecIdKey),
          'bio-secret',
        );
      },
    );

    test('logout removes both copies, even after a failed write', () async {
      secure.failWrites = true;
      final saving = StorageService.saveMap(StorageConstants.userInfo, profile);
      StorageService.remove(StorageConstants.userInfo);
      await saving;
      await StorageService.save(StorageConstants.token, 'x'); // flush queue

      expect(StorageService.getMap(StorageConstants.userInfo), isNull);
      expect(GetStorage().read(StorageConstants.userInfo), isNull);
      expect(secure.values.containsKey(StorageConstants.userInfo), isFalse);
    });

    test(
      'save(userInfo, map) and save(userInfo, null) work as before',
      () async {
        await StorageService.save(StorageConstants.userInfo, {'id': 1});
        expect(await StorageService.read(StorageConstants.userInfo), {'id': 1});
        await StorageService.save(StorageConstants.userInfo, null);
        expect(await StorageService.read(StorageConstants.userInfo), isNull);
      },
    );
  });
}
