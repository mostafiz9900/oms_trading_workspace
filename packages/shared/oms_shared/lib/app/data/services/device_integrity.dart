import 'package:flutter/foundation.dart';
import 'package:getxify/getxify.dart';
import 'package:safe_device/safe_device.dart';
import 'package:safe_device/safe_device_config.dart';

import '../../core/utils/helpers/log_helper.dart';

/// Rooted (Android) / jailbroken (iOS) check, done once per app run.
///
/// On such a phone the Keystore / Keychain protection of the biometric keys
/// can be bypassed, so fingerprint login and fingerprint confirmation are
/// turned off there (password login still works). The check runs on the
/// phone only (RootBeer / DTTJailbreakDetection via safe_device); nothing is
/// sent anywhere. A failing check counts as "not compromised", so a plugin
/// problem never locks a live user out.
class DeviceIntegrity {
  DeviceIntegrity._();

  /// The platform check; tests replace it.
  @visibleForTesting
  static Future<bool> Function() checker = _platformCheck;

  static Future<bool>? _result;

  static Future<bool> isCompromised() => _result ??= _run();

  static Future<bool> _run() async {
    try {
      return await checker();
    } catch (error) {
      printLog('Device integrity check failed: $error');
      return false;
    }
  }

  static Future<bool> _platformCheck() async {
    if (!GetPlatform.isAndroid && !GetPlatform.isIOS) return false;
    // Mock-location checking off: it is not needed here, and its location
    // permissions are removed from the app manifests.
    SafeDevice.init(const SafeDeviceConfig(mockLocationCheckEnabled: false));
    return SafeDevice.isJailBroken;
  }

  @visibleForTesting
  static void reset({Future<bool> Function()? check}) {
    _result = null;
    checker = check ?? _platformCheck;
  }
}
