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

    test('saveMap(userInfo) drops token, keeps the profile', () async {
      final profile = loginProfile();

      await StorageService.saveMap(StorageConstants.userInfo, profile);

      final stored = GetStorage().read(StorageConstants.userInfo) as Map;
      expect(stored.containsKey('token'), isFalse);
      expect(stored['username'], 'client1');
      expect(stored['user_detail'], {'bo_id': '1201234567890123'});
      expect(StorageService.getMap(StorageConstants.userInfo)!['id'], 42);
      expect(profile.containsKey('token'), isTrue, reason: 'caller map untouched');
    });

    test('other maps are saved as given', () async {
      await StorageService.saveMap('other', {'token': 'kept'});
      expect(GetStorage().read('other'), {'token': 'kept'});
    });

    test('upgrade: token copy in an existing userInfo is removed', () async {
      await GetStorage().write(StorageConstants.userInfo, loginProfile());
      await GetStorage().write(StorageConstants.token, 'jwt-access');

      await StorageService.initSecure();

      final stored = GetStorage().read(StorageConstants.userInfo) as Map;
      expect(stored.containsKey('token'), isFalse);
      expect(stored['email'], 'client@house.test');
      expect(
        await StorageService.read(StorageConstants.token),
        'jwt-access',
        reason: 'session kept (from the secure store)',
      );
    });

    test('upgrade: a userInfo without token is left as it is', () async {
      await GetStorage().write(StorageConstants.userInfo, {'id': 7});
      await StorageService.initSecure();
      expect(GetStorage().read(StorageConstants.userInfo), {'id': 7});
    });
  });
}
