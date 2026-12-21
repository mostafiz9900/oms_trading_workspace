import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/values/biometric_config.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/models/biometric_account.dart';
import 'package:oms_shared/app/data/models/response/user_profile.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/biometric_key_store.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/auth/controllers/biometric_controller.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/routes/app_routes.dart';
import 'package:trading_core/trading_core.dart';

import '../../../helpers/fake_biometric_key_store.dart';
import '../../../helpers/fake_socket.dart';
import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

class _Repo implements HomeRepository {
  bool accept = true;
  int logoutCalls = 0;
  final sent = <(String?, bool)>[];

  @override
  Future<ApiResponse<String>?> biometricActive(
    String? bioToken,
    bool isActive,
  ) async {
    sent.add((bioToken, isActive));
    return accept ? ApiResponse.success('ok') : ApiResponse.error('refused');
  }

  @override
  Future<ApiResponse<dynamic>> logout() async {
    logoutCalls++;
    return ApiResponse.success(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _QuietHomeController extends HomeController {
  _QuietHomeController(HomeRepository repo) : super(homeRepository: repo) {
    // The order-form fields onInit creates (onClose disposes them).
    disclosedQtyTextEditField = TextEditingController();
    qtyTextEditField = TextEditingController();
    minQtyTextEditField = TextEditingController();
    tradPriceTextEditField = TextEditingController();
    tradePriceFocusNode = FocusNode();
  }

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  Future<void> onReady() async {}
}

/// Drawer "Biometric Enable / Disable" in the secure flow.
void main() {
  late _Repo repo;
  late FakeBiometricKeyStore store;
  late BiometricController bio;
  late HomeController home;

  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });
  setUp(() async {
    await clearTestStorage();
    BiometricConfig.secureMultiAccount = true;
    setTestNetwork('wifi');
    await StorageService.save(StorageConstants.token, 'user-token');
    await StorageService.save(StorageConstants.refreshToken, 'refresh');
    // Not a fresh install: the controller has nothing to prepare (its
    // prepare step would otherwise wait on storage IO outside the fake clock).
    await StorageService.save('biometric_v2_installed', 'true');
    repo = _Repo();
    store = FakeBiometricKeyStore();
    Get.put<HomeRepository>(repo);
    Get.put(MarketSocketService());
    Get.put(CompaniesController());
    Get.put(MarketIndexController(repo));
    Get.put(
      WebSocketService(
        connector: FakeChannel.new,
        onlineChanges: const Stream.empty(),
      ),
    );
    bio = Get.put<BiometricController>(
      BiometricController(keyStore: store, wipeOnFreshInstall: false),
      tag: 'biometric_Con',
    );
    home = Get.put<HomeController>(_QuietHomeController(repo));
    home.userInfo = UserProfile(
      id: 7,
      email: 'a@x.com',
      username: '1201950000004321',
      userDetail: UserDetail(boId: '1201950000004321'),
    );
  });
  tearDown(Get.reset);

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    GetMaterialApp(
      initialRoute: '/',
      getPages: [
        GetPage(name: '/', page: () => const SizedBox.shrink()),
        GetPage(name: Routes.LOGIN, page: () => const SizedBox.shrink()),
      ],
    ),
  );

  // Snackbars leak into the next test unless they run out first (gotcha):
  // pump in 100 ms steps, then close what is left.
  Future<void> finish(WidgetTester tester) async {
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    Get.delete<HomeController>(force: true);
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('enable: key behind the fingerprint, same key to the server', (
    tester,
  ) async {
    await pump(tester);

    await home.toggleSecureBiometric();
    await tester.pump(const Duration(milliseconds: 100));

    final account = bio.accounts.single;
    expect(account.boId, '1201950000004321');
    expect(account.email, 'a@x.com');
    expect(store.prompts, ['write'], reason: 'exactly one prompt');
    expect(repo.sent.single, (store.keys[account.slot], true));
    expect(repo.logoutCalls, 1, reason: 'unchanged: sign in again');
    await finish(tester);
  });

  testWidgets('enable cancelled: nothing sent, nothing saved, no logout', (
    tester,
  ) async {
    await pump(tester);
    store.failNext = BiometricFailure.cancelled;

    await home.toggleSecureBiometric();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.sent, isEmpty);
    expect(bio.accounts, isEmpty);
    expect(repo.logoutCalls, 0);
    expect(find.byType(SnackBar), findsNothing, reason: 'cancel is silent');
    expect(Get.isSnackbarOpen, isFalse);
    await finish(tester);
  });

  testWidgets('enable refused by the server: no account on the phone', (
    tester,
  ) async {
    await pump(tester);
    repo.accept = false;

    await home.toggleSecureBiometric();
    await tester.pump(const Duration(milliseconds: 100));

    expect(bio.accounts, isEmpty);
    expect(repo.logoutCalls, 0);
    await finish(tester);
  });

  testWidgets('phone already has the max: no prompt, nothing sent', (
    tester,
  ) async {
    await pump(tester);
    for (var i = 0; i < BiometricConfig.maxAccounts; i++) {
      await bio.saveAccount(BiometricAccount(boId: 'other$i', slot: 's$i'));
    }

    await home.toggleSecureBiometric();
    await tester.pump(const Duration(milliseconds: 100));

    expect(store.prompts, isEmpty);
    expect(repo.sent, isEmpty);
    expect(bio.accountFor('1201950000004321'), isNull);
    await finish(tester);
  });

  testWidgets('disable: only this account; other accounts stay', (
    tester,
  ) async {
    await pump(tester);
    await bio.saveAccount(
      const BiometricAccount(boId: '1201950000004321', slot: 'mine'),
    );
    await bio.saveAccount(const BiometricAccount(boId: 'other', slot: 'x'));

    await home.toggleSecureBiometric();
    await tester.pump(const Duration(milliseconds: 100));

    expect(store.prompts, ['confirm']);
    expect(repo.sent.single, (null, false));
    expect(bio.accounts.map((a) => a.boId), ['other']);
    await finish(tester);
  });

  testWidgets('disable refused by the server: account kept, no logout', (
    tester,
  ) async {
    await pump(tester);
    await bio.saveAccount(
      const BiometricAccount(boId: '1201950000004321', slot: 'mine'),
    );
    repo.accept = false;

    await home.toggleSecureBiometric();
    await tester.pump(const Duration(milliseconds: 100));

    expect(bio.accountFor('1201950000004321'), isNotNull);
    expect(repo.logoutCalls, 0);
    await finish(tester);
  });
}
