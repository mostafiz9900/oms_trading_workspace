import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/core/utils/functions/network_util.dart';

import '../../../helpers/test_env.dart';

/// The check before favourites / account / login requests reads the phone's
/// connectivity (no DNS round trip per tap).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('wifi or mobile data: connected', () async {
    setTestNetwork('wifi');
    expect(await NetworkUtil.checkInternetConnection(), isTrue);
    setTestNetwork('mobile');
    expect(await NetworkUtil.checkInternetConnection(), isTrue);
  });

  test('no network: not connected', () async {
    setTestNetwork('none');
    expect(await NetworkUtil.checkInternetConnection(), isFalse);
  });

  test('connectivity unavailable: the request is allowed to try', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/connectivity'),
          (call) async => throw PlatformException(code: 'unavailable'),
        );
    expect(await NetworkUtil.checkInternetConnection(), isTrue);
  });
}
