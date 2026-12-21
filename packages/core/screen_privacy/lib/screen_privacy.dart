import 'package:flutter/services.dart';

/// Native switch that hides the app's content from screenshots, screen
/// recording and the recent-apps / app-switcher preview.
///
/// - Android: `FLAG_SECURE` on the activity window (screenshots and
///   recordings come out black, the recent-apps preview is blank).
/// - iOS: a blur cover while the app is in the app switcher or while the
///   screen is being recorded or mirrored (iOS cannot block screenshots).
///
/// Which screens are secure is decided by the app; this only flips the
/// switch. Every failure is swallowed: privacy must never break a screen.
abstract final class ScreenPrivacy {
  static const MethodChannel channel = MethodChannel(
    'com.oms.core/screen_privacy',
  );

  static Future<void> setSecure(bool secure) async {
    try {
      await channel.invokeMethod<void>('setSecure', secure);
    } on MissingPluginException {
      // Tests and platforms without the plugin.
    } on PlatformException {
      // Never let privacy break the screen.
    }
  }
}
