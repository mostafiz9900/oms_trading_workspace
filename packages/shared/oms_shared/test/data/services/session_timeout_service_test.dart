import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:oms_shared/app/core/values/session_timeout_config.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/services/session_timeout_service.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/auth/controllers/token_controller.dart';
import 'package:oms_shared/app/routes/app_routes.dart';

import '../../helpers/fake_storage.dart';

void main() {
  setUpAll(initTestStorage);

  setUp(() async {
    await clearTestStorage();
    await StorageService.save(StorageConstants.token, 'active-token');
    await StorageService.save(StorageConstants.refreshToken, 'refresh-token');
  });

  tearDown(Get.reset);

  testWidgets('keeps the session for 4:59 and logs out at 5:00', (
    tester,
  ) async {
    Get.put<SessionTimeoutService>(SessionTimeoutService(), permanent: true);

    await tester.pumpWidget(
      GetMaterialApp(
        initialRoute: Routes.HOME,
        getPages: [
          GetPage(name: Routes.HOME, page: () => const Scaffold()),
          GetPage(name: Routes.LOGIN, page: () => const Scaffold()),
        ],
      ),
    );
    await tester.pump();

    Get.find<SessionTimeoutService>().didChangeAppLifecycleState(
      AppLifecycleState.hidden,
    );
    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(Get.currentRoute, Routes.HOME);
    expect(StorageService.readSync<String>(StorageConstants.token), isNotNull);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(Get.currentRoute, Routes.LOGIN);
    expect(StorageService.readSync<String>(StorageConstants.token), isNull);
    expect(
      StorageService.readSync<String>(StorageConstants.refreshToken),
      isNull,
    );
    expect(
      StorageService.readSync<int>(
        SessionTimeoutConfig.backgroundedAtStorageKey,
      ),
      isNull,
    );
  });

  group('foreground idle timeout (15 min without a touch)', () {
    Future<void> pumpApp(
      WidgetTester tester, {
      String route = Routes.HOME,
    }) async {
      Get.put<SessionTimeoutService>(SessionTimeoutService(), permanent: true);
      await tester.pumpWidget(
        GetMaterialApp(
          initialRoute: route,
          getPages: [
            GetPage(name: Routes.HOME, page: () => const Scaffold()),
            GetPage(name: Routes.LOGIN, page: () => const Scaffold()),
          ],
        ),
      );
      await tester.pump();
    }

    testWidgets('logs out after 15:00 without a touch, not at 14:59', (
      tester,
    ) async {
      Get.put<TokenController>(TokenController());
      await pumpApp(tester);

      await tester.pump(const Duration(minutes: 14, seconds: 59));
      expect(Get.currentRoute, Routes.HOME);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      final secure = StorageService.secureStore as FakeSecureValueStore;
      expect(Get.currentRoute, Routes.LOGIN);
      expect(StorageService.readSync<String>(StorageConstants.token), isNull);
      expect(
        StorageService.readSync<String>(StorageConstants.refreshToken),
        isNull,
      );
      expect(secure.values.containsKey(StorageConstants.token), isFalse);
      expect(secure.values.containsKey(StorageConstants.refreshToken), isFalse);
      expect(Get.isRegistered<TokenController>(), isFalse);
    });

    testWidgets('a touch restarts the 15 minutes', (tester) async {
      await pumpApp(tester);

      await tester.pump(const Duration(minutes: 10));
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(minutes: 14));
      expect(Get.currentRoute, Routes.HOME, reason: '24 min, last touch 14');

      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(Get.currentRoute, Routes.LOGIN);
    });

    testWidgets('in the background only the 5-minute rule counts', (
      tester,
    ) async {
      await pumpApp(tester);
      final service = Get.find<SessionTimeoutService>();

      await tester.pump(const Duration(minutes: 14));
      service.didChangeAppLifecycleState(AppLifecycleState.hidden);
      await tester.pump(const Duration(minutes: 2));
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump(const Duration(minutes: 14));
      expect(Get.currentRoute, Routes.HOME, reason: 'idle restarted on resume');
    });

    testWidgets('no session: nothing happens', (tester) async {
      StorageService.remove(StorageConstants.token);
      await pumpApp(tester, route: Routes.LOGIN);

      await tester.pump(const Duration(minutes: 30));
      expect(Get.currentRoute, Routes.LOGIN);
    });

    testWidgets(
      'guest mode (no token) on Home is not redirected after 5+ min in background',
      (tester) async {
        StorageService.remove(StorageConstants.token);
        StorageService.remove(StorageConstants.refreshToken);
        await pumpApp(tester, route: Routes.HOME);
        final service = Get.find<SessionTimeoutService>();

        service.didChangeAppLifecycleState(AppLifecycleState.hidden);
        expect(
          StorageService.readSync<int>(
            SessionTimeoutConfig.backgroundedAtStorageKey,
          ),
          isNull,
        );

        await tester.pump(const Duration(minutes: 6));
        service.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(Get.currentRoute, Routes.HOME);
      },
    );
  });
}
