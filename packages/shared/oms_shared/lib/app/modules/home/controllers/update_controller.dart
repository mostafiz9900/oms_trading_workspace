import 'package:flutter_in_store_app_version_checker/flutter_in_store_app_version_checker.dart';

import '../../../core/utils/helpers/log_helper.dart';
import '../../../core/values/app_config.dart';

import 'package:getxify/getxify.dart';

/// Force-update check against the Play Store / App Store.
///
/// Uses flutter_in_store_app_version_checker only. new_version_plus (which
/// did the same check) was removed on 2026-11-22: it pins win32 5 and so
/// blocked flutter_secure_storage 11 (biometric prompt on every read).
/// Rule unchanged: the store version is newer than this app → force update.
class UpdateController extends GetxController {
  bool forceUpdate = false;
  String updateUrl = "";

  /// This app's version as the checker read it (shown in the dialog).
  String? currentVersion;

  // Latest versions
  String androidLatestVersion = "1.0.8";
  String iosLatestVersion = "1.0.3";

  // Store URLs
  String get androidUrl => AppConfig.profile.store.playStoreUrl;
  String get iosUrl => AppConfig.profile.store.appStoreUrl;

  @override
  void onInit() {
    super.onInit();
    checkVersion();
  }

  final _checker = InStoreAppVersionChecker.instance;

  Future<void> checkVersion() async {
    try {
      final result = await _checker.checkUpdate(
        InStoreAppVersionCheckerParams(
          packageName: GetPlatform.isIOS
              ? AppConfig.profile.store.iosBundleId
              : AppConfig.profile.store.androidPackageId,
          locale: 'en',
        ),
      );
      printLog('App url         : ${result.appURL}');
      printLog('Can update      : ${result.canUpdate}');
      printLog('Current version : ${result.currentVersion}');
      printLog('New version     : ${result.newVersion}');
      printLog('Error           : ${result.errorMessage}');
      applyStoreVersion(
        current: result.currentVersion,
        latest: result.newVersion,
        storeUrl: result.appURL,
      );
    } catch (e) {
      forceUpdate = false;
      update();
      printLog("Version check failed: $e");
    }
  }

  static const Set<String> _allowedStoreHosts = {
    'play.google.com',
    'apps.apple.com',
    'itunes.apple.com',
  };

  /// Returns [candidate] only when it is a valid `https` link on an official
  /// Play Store / App Store host; otherwise falls back to the configured store
  /// URL for the current platform.
  static String safeStoreUrl(
    String? candidate, {
    required String fallback,
  }) {
    final trimmed = candidate?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      final uri = Uri.tryParse(trimmed);
      if (uri != null &&
          uri.scheme == 'https' &&
          _allowedStoreHosts.contains(uri.host.toLowerCase())) {
        return trimmed;
      }
    }
    return fallback;
  }

  /// Turns on the force-update dialog when [latest] (store) is newer than
  /// [current] (this app).
  void applyStoreVersion({
    required String? current,
    required String? latest,
    String? storeUrl,
  }) {
    if (latest == null || !isLower(current, latest)) return;
    forceUpdate = true;
    currentVersion = current;
    updateUrl = safeStoreUrl(
      storeUrl,
      fallback: GetPlatform.isIOS ? iosUrl : androidUrl,
    );
    androidLatestVersion = latest;
    iosLatestVersion = latest;
    update();
  }

  /// `1.2.3` < `1.2.10`; build suffixes (`+45`) are ignored.
  static bool isLower(String? current, String? latest) {
    if (current == null || latest == null) return false;

    List<int> parts(String v) => v
        .split('+')
        .first
        .split('.')
        .map((e) => int.tryParse(e.trim()) ?? 0)
        .toList();
    final c = parts(current);
    final l = parts(latest);

    // normalize length
    while (c.length < l.length) {
      c.add(0);
    }
    while (l.length < c.length) {
      l.add(0);
    }

    for (int i = 0; i < l.length; i++) {
      if (c[i] < l[i]) return true;
      if (c[i] > l[i]) return false;
    }
    return false;
  }
}
