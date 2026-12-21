import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/values/biometric_config.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/models/biometric_account.dart';
import 'package:oms_shared/app/data/models/response/user_profile.dart';
import 'package:oms_shared/app/data/repositories/auth_repository.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/biometric_key_store.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/auth/controllers/auth_controller.dart';
import 'package:oms_shared/app/modules/auth/controllers/biometric_controller.dart';
import 'package:oms_shared/app/modules/auth/controllers/password_reset_controller.dart';
import 'package:oms_shared/app/routes/app_routes.dart';
import 'package:trading_core/trading_core.dart';

import '../../../helpers/fake_biometric_key_store.dart';
import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

/// The server logs a key into the BO id it was registered for.
class _AuthRepo extends Fake implements AuthRepository {
  _AuthRepo(this.boIdForKey);
  final Map<String, String> boIdForKey;
  final sentKeys = <String>[];

  @override
  Future<ApiResponse<UserProfile>> loginBiometric(String bioToken) async {
    sentKeys.add(bioToken);
    final boId = boIdForKey[bioToken];
    if (boId == null) return ApiResponse.error('Invalid key');
    return ApiResponse.success(
      UserProfile(
        id: 1,
        username: boId,
        email: '$boId@x.com',
        userDetail: UserDetail(boId: boId),
      ),
    );
  }
}

class _HomeRepo extends Fake implements HomeRepository {
  @override
  Future<ApiResponse<dynamic>> changePassword(String old, String next) async =>
      ApiResponse.success('Password changed');
}

void main() {
  late FakeBiometricKeyStore store;
  late BiometricController bio;

  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });
  setUp(() async {
    await clearTestStorage();
    BiometricConfig.secureMultiAccount = true;
    setTestNetwork('wifi');
    await StorageService.save('biometric_v2_installed', 'true');
    store = FakeBiometricKeyStore();
    bio = Get.put<BiometricController>(
      BiometricController(keyStore: store, wipeOnFreshInstall: false),
      tag: 'biometric_Con',
    );
  });
  tearDown(Get.reset);

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    GetMaterialApp(
      initialRoute: '/',
      getPages: [
        GetPage(name: '/', page: () => const SizedBox.shrink()),
        GetPage(name: Routes.HOME, page: () => const Text('HOME')),
        GetPage(name: Routes.LOGIN, page: () => const Text('LOGIN')),
      ],
    ),
  );

  Future<void> finish(WidgetTester tester) async {
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
  }

  /// Account [boId] enabled on this phone with key `key-<boId>`.
  Future<BiometricAccount> enabled(String boId, {int lastUsedAt = 0}) async {
    final slot = 'slot-$boId';
    store.keys[slot] = 'key-$boId';
    final account = BiometricAccount(
      boId: boId,
      slot: slot,
      email: '$boId@x.com',
      lastUsedAt: lastUsedAt,
    );
    await bio.saveAccount(account);
    return account;
  }

  Future<BiometricAccountChoice?> neverAsked() async =>
      fail('chooser must not open');

  testWidgets('one account: logs straight in with its own key', (tester) async {
    await pump(tester);
    await enabled('A');
    final repo = _AuthRepo({'key-A': 'A'});
    final auth = AuthController(authRepository: repo);

    await auth.startSecureBiometricLogin(choose: neverAsked);
    await tester.pump(const Duration(milliseconds: 100));

    expect(store.prompts, ['read'], reason: 'one fingerprint prompt');
    expect(repo.sentKeys, ['key-A']);
    expect(bio.accounts.single.lastUsedAt, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 500)); // route transition
    expect(find.text('HOME'), findsOne);
    await finish(tester);
  });

  testWidgets('two accounts: the picked one logs in, never the other', (
    tester,
  ) async {
    await pump(tester);
    await enabled('A', lastUsedAt: 2);
    final b = await enabled('B', lastUsedAt: 1);
    final repo = _AuthRepo({'key-A': 'A', 'key-B': 'B'});
    final auth = AuthController(authRepository: repo);

    await auth.startSecureBiometricLogin(
      choose: () async => BiometricAccountChoice(b),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.sentKeys, ['key-B']);
    expect(bio.accounts.first.boId, 'B', reason: 'now last used');
    await finish(tester);
  });

  testWidgets('chooser dismissed: no prompt, no login', (tester) async {
    await pump(tester);
    await enabled('A');
    await enabled('B');
    final repo = _AuthRepo({});
    final auth = AuthController(authRepository: repo);

    await auth.startSecureBiometricLogin(choose: () async => null);

    expect(store.prompts, isEmpty);
    expect(repo.sentKeys, isEmpty);
    await finish(tester);
  });

  testWidgets('prompt cancelled: nothing sent, nothing shown', (tester) async {
    await pump(tester);
    await enabled('A');
    final repo = _AuthRepo({'key-A': 'A'});
    final auth = AuthController(authRepository: repo);
    store.failNext = BiometricFailure.cancelled;

    await auth.startSecureBiometricLogin(choose: neverAsked);
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.sentKeys, isEmpty);
    expect(Get.isSnackbarOpen, isFalse);
    expect(bio.accounts, hasLength(1), reason: 'kept');
    await finish(tester);
  });

  testWidgets('lockout: told to wait or use the password', (tester) async {
    await pump(tester);
    await enabled('A');
    final auth = AuthController(authRepository: _AuthRepo({}));
    store.failNext = BiometricFailure.lockout;

    await auth.startSecureBiometricLogin(choose: neverAsked);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('Too many attempts'), findsOne);
    await finish(tester);
  });

  testWidgets('fingerprints changed: account removed, told why', (
    tester,
  ) async {
    await pump(tester);
    final a = await enabled('A');
    store.keys.remove(a.slot);
    final repo = _AuthRepo({'key-A': 'A'});
    final auth = AuthController(authRepository: repo);

    await auth.startSecureBiometricLogin(choose: neverAsked);
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.sentKeys, isEmpty);
    expect(bio.accounts, isEmpty);
    expect(find.textContaining('fingerprints on this phone changed'), findsOne);
    await finish(tester);
  });

  testWidgets('login from before the update: moved into the secure store', (
    tester,
  ) async {
    await pump(tester);
    await StorageService.save('biometric_enabled', 'true');
    await StorageService.save(StorageConstants.deviceSecIdKey, 'old-key');
    final repo = _AuthRepo({'old-key': '1201950000004321'});
    final auth = AuthController(authRepository: repo);

    await auth.startSecureBiometricLogin(choose: neverAsked);
    await tester.pump(const Duration(milliseconds: 100));

    expect(store.prompts, ['write'], reason: 'the store prompt is the check');
    expect(repo.sentKeys, ['old-key']);
    final account = bio.accounts.single;
    expect(account.boId, '1201950000004321');
    expect(store.keys[account.slot], 'old-key');
    expect(bio.hasLegacyLogin, isFalse);
    expect(await StorageService.read(StorageConstants.deviceSecIdKey), isNull);
    await finish(tester);
  });

  testWidgets('password changed in the app: its fingerprint login off', (
    tester,
  ) async {
    await pump(tester);
    await enabled('A');
    await enabled('B');
    await StorageService.saveMap(
      StorageConstants.userInfo,
      UserProfile(
        id: 1,
        username: 'A',
        userDetail: UserDetail(boId: 'A'),
      ).toJson(),
    );
    final reset = PasswordResetController(_HomeRepo());

    await reset.changePassword();
    await tester.pump(const Duration(milliseconds: 100));

    expect(bio.accounts.map((a) => a.boId), ['B']);
    await finish(tester);
  });

  testWidgets(
    'password change clears legacy biometric key for owner and loginBiometric resets isLoading to false',
    (tester) async {
      await pump(tester);
      await StorageService.save(StorageConstants.deviceSecIdKey, 'legacy-k1');
      await bio.enableBiometric();
      await bio.rememberOwner(1);
      expect(bio.hasLegacyLogin, isTrue);

      // Different user (id 2) changing password must NOT wipe user 1's legacy key.
      await StorageService.saveMap(
        StorageConstants.userInfo,
        UserProfile(
          id: 2,
          username: 'B',
          userDetail: UserDetail(boId: 'B'),
        ).toJson(),
      );
      final reset = PasswordResetController(_HomeRepo());
      await reset.changePassword();
      await tester.pump(const Duration(milliseconds: 100));
      expect(bio.hasLegacyLogin, isTrue);

      // Owner (id 1) changing password MUST revoke their legacy key.
      await StorageService.saveMap(
        StorageConstants.userInfo,
        UserProfile(
          id: 1,
          username: 'A',
          userDetail: UserDetail(boId: 'A'),
        ).toJson(),
      );
      await reset.changePassword();
      await tester.pump(const Duration(milliseconds: 100));
      expect(bio.hasLegacyLogin, isFalse);
      expect(await StorageService.read(StorageConstants.deviceSecIdKey), isNull);

      // Successful loginBiometric leaves isLoading == false.
      final account = await enabled('C');
      final auth = AuthController(authRepository: _AuthRepo({'key-C': 'C'}));
      await auth.loginWithSecureBiometric(account);
      await tester.pump(const Duration(milliseconds: 100));
      expect(auth.isLoading, isFalse);
      await finish(tester);
    },
  );
}
