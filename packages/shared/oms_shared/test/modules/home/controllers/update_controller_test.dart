import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/modules/home/controllers/update_controller.dart';

import '../../../helpers/test_env.dart';

/// Force update when the store has a newer version (same rule as before
/// new_version_plus was removed).
void main() {
  setUpAll(initTestAppConfig);

  group('isLower', () {
    test('compares each part as a number', () {
      expect(UpdateController.isLower('1.2.3', '1.2.10'), isTrue);
      expect(UpdateController.isLower('1.10.0', '1.9.9'), isFalse);
      expect(UpdateController.isLower('2.0', '2.0.1'), isTrue);
      expect(UpdateController.isLower('2.0.0', '2.0'), isFalse);
    });

    test('build numbers and missing values do not force an update', () {
      expect(UpdateController.isLower('1.0.8+45', '1.0.8+50'), isFalse);
      expect(UpdateController.isLower('1.0.8+45', '1.0.9'), isTrue);
      expect(UpdateController.isLower(null, '1.0.9'), isFalse);
      expect(UpdateController.isLower('1.0.8', null), isFalse);
    });
  });

  test('newer store version: force update with the store link', () {
    final c = UpdateController()
      ..applyStoreVersion(
        current: '1.0.8',
        latest: '1.0.9',
        storeUrl: 'https://play.example/app',
      );
    expect(c.forceUpdate, isTrue);
    expect(c.updateUrl, 'https://play.example/app');
    expect(c.androidLatestVersion, '1.0.9');
    expect(c.currentVersion, '1.0.8', reason: 'shown in the dialog');
  });

  test('same or older store version: no force update', () {
    final c = UpdateController()
      ..applyStoreVersion(current: '1.0.9', latest: '1.0.9', storeUrl: 'x');
    expect(c.forceUpdate, isFalse);
    c.applyStoreVersion(current: '1.0.9', latest: '1.0.8', storeUrl: 'x');
    expect(c.forceUpdate, isFalse);
  });

  test('no store link from the checker: the house store URL', () {
    final c = UpdateController()
      ..applyStoreVersion(current: '1.0.8', latest: '2.0.0');
    expect(c.forceUpdate, isTrue);
    expect(c.updateUrl, anyOf(c.androidUrl, c.iosUrl));
  });
}
