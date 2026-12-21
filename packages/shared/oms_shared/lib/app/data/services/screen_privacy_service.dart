import 'package:flutter/foundation.dart';
import 'package:screen_privacy/screen_privacy.dart';

/// Turns screen privacy (Android `FLAG_SECURE`, iOS cover in the app
/// switcher / while recording) on while at least one sensitive screen is
/// shown: Trade, Portfolio, order confirm, OTP, withdrawal. Screens join and
/// leave through `SecureScreen`; the native switch flips only on the first
/// join and the last leave.
abstract final class ScreenPrivacyService {
  static final Set<Object> _owners = {};

  /// The native call; tests replace it.
  @visibleForTesting
  static Future<void> Function(bool secure) setSecure = ScreenPrivacy.setSecure;

  static bool get isSecure => _owners.isNotEmpty;

  static void acquire(Object owner) {
    final wasSecure = isSecure;
    _owners.add(owner);
    if (!wasSecure) setSecure(true);
  }

  static void release(Object owner) {
    if (!_owners.remove(owner)) return;
    if (!isSecure) setSecure(false);
  }

  @visibleForTesting
  static void reset() {
    _owners.clear();
    setSecure = ScreenPrivacy.setSecure;
  }
}
