import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/core/utils/helpers/app_helper.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/auth/controllers/biometric_controller.dart';

import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

void main() {
  late BiometricController bio;

  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });
  setUp(() async {
    await clearTestStorage();
    bio = BiometricController(); // not put: no local_auth calls in onInit
  });

  test('enable / disable is remembered', () async {
    await bio.enableBiometric();
    expect(await bio.isBiometricEnabled(), isTrue);
    await bio.disableBiometric();
    expect(await bio.isBiometricEnabled(), isFalse);
  });

  test('owner is recorded and forgotten', () async {
    await bio.rememberOwner(7);
    expect(await StorageService.read('biometric_owner_id'), '7');
    bio.forgetOwner();
    expect(await StorageService.read('biometric_owner_id'), isNull);
  });

  // The server logs a key into the account that registered it last: two
  // accounts must never get the same key.
  test('every enable gets a new key, also for the same user', () {
    final keys = {
      for (var i = 0; i < 50; i++) Helpers.newBiometricKey(i.isEven ? 1 : 2),
    };
    expect(keys, hasLength(50));
    expect(keys.every((k) => RegExp(r'^[0-9a-f]{64}$').hasMatch(k)), isTrue);
  });
}
