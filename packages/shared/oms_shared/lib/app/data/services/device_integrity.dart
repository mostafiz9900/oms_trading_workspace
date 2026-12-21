import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:getxify/getxify.dart';
import 'package:safe_device/safe_device.dart';
import 'package:safe_device/safe_device_config.dart';

import '../../core/utils/helpers/log_helper.dart';

/// Receives a finding as a non-fatal error (the app passes its Crashlytics
/// reporter from `runOmsApp`).
typedef IntegrityReporter = void Function(
  Object error,
  StackTrace? stack, {
  required bool fatal,
});

/// What [DeviceIntegrity] found on this phone.
class DeviceIntegrityReport {
  const DeviceIntegrityReport({
    this.rooted = false,
    this.emulator = false,
    this.hooked = false,
  });

  final bool rooted;
  final bool emulator;
  final bool hooked;

  /// Rooted / jailbroken or a hooking tool: the Keystore / Keychain
  /// protection of the biometric keys can be bypassed.
  bool get limitsSensitive => rooted || hooked;

  List<String> get findings => [
    if (rooted) 'rooted_or_jailbroken',
    if (emulator) 'emulator',
    if (hooked) 'hooking_tool',
  ];
}

/// Sent to crash reporting (non-fatal) when a phone has a finding.
class DeviceIntegrityFinding implements Exception {
  const DeviceIntegrityFinding(this.findings);
  final List<String> findings;

  @override
  String toString() => 'DeviceIntegrityFinding: ${findings.join(', ')}';
}

/// Rooted / jailbroken, emulator and hooking-tool (Frida) checks, done once
/// per app run (OWASP M-7, "report + limit", user 2026-12-06).
///
/// - Rooted / jailbroken or hooked: fingerprint login and fingerprint
///   confirmation are turned off (password login still works).
/// - Emulator: reported only.
/// - Any finding is reported once per run to crash reporting (non-fatal).
///   The app itself is never blocked.
///
/// Checks run on the phone only (RootBeer / DTTJailbreakDetection via
/// safe_device, process maps, Frida's default port). A failing check counts
/// as "nothing found", so a plugin problem never locks a live user out.
class DeviceIntegrity {
  DeviceIntegrity._();

  /// Root / jailbreak check; tests replace it.
  @visibleForTesting
  static Future<bool> Function() checker = _rootCheck;

  /// Emulator check; tests replace it.
  @visibleForTesting
  static Future<bool> Function() emulatorChecker = _emulatorCheck;

  /// Hooking-tool check; tests replace it.
  @visibleForTesting
  static Future<bool> Function() hookChecker = _hookCheck;

  /// Set by `runOmsApp` (release builds send it to Crashlytics).
  static IntegrityReporter? reporter;

  static Future<DeviceIntegrityReport>? _result;
  static bool _safeDeviceReady = false;

  /// All checks, run once and reported once.
  static Future<DeviceIntegrityReport> report() => _result ??= _run();

  /// True when fingerprint features must stay off on this phone.
  static Future<bool> isCompromised() async => (await report()).limitsSensitive;

  static Future<DeviceIntegrityReport> _run() async {
    final results = await Future.wait([
      _safe(checker, 'root'),
      _safe(emulatorChecker, 'emulator'),
      _safe(hookChecker, 'hook'),
    ]);
    final result = DeviceIntegrityReport(
      rooted: results[0],
      emulator: results[1],
      hooked: results[2],
    );
    if (result.findings.isNotEmpty) {
      printLog('Device integrity: ${result.findings}');
      try {
        reporter?.call(
          DeviceIntegrityFinding(result.findings),
          StackTrace.current,
          fatal: false,
        );
      } catch (error) {
        printLog('Device integrity report failed: $error');
      }
    }
    return result;
  }

  static Future<bool> _safe(Future<bool> Function() check, String name) async {
    try {
      return await check();
    } catch (error) {
      printLog('Device integrity $name check failed: $error');
      return false;
    }
  }

  static bool get _mobile => GetPlatform.isAndroid || GetPlatform.isIOS;

  static void _initSafeDevice() {
    if (_safeDeviceReady) return;
    // Mock-location checking off: it is not needed here, and its location
    // permissions are removed from the app manifests.
    SafeDevice.init(const SafeDeviceConfig(mockLocationCheckEnabled: false));
    _safeDeviceReady = true;
  }

  static Future<bool> _rootCheck() async {
    if (!_mobile) return false;
    _initSafeDevice();
    return SafeDevice.isJailBroken;
  }

  static Future<bool> _emulatorCheck() async {
    if (!_mobile) return false;
    _initSafeDevice();
    return !await SafeDevice.isRealDevice;
  }

  /// Frida injected into this process (its agent / gadget shows up in the
  /// process maps on Android) or a Frida server on its default port.
  static Future<bool> _hookCheck() async {
    if (!_mobile) return false;
    if (GetPlatform.isAndroid) {
      final maps = await File('/proc/self/maps').readAsString();
      if (hookSignature.hasMatch(maps)) return true;
    }
    try {
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        27042,
        timeout: const Duration(milliseconds: 300),
      );
      socket.destroy();
      return true;
    } on SocketException {
      return false;
    }
  }

  /// Library names a hooking tool leaves in `/proc/self/maps`.
  @visibleForTesting
  static final hookSignature = RegExp(
    r'frida|gum-js-loop|gmain-frida|linjector',
    caseSensitive: false,
  );

  @visibleForTesting
  static void reset({
    Future<bool> Function()? check,
    Future<bool> Function()? emulator,
    Future<bool> Function()? hook,
    IntegrityReporter? report,
  }) {
    _result = null;
    checker = check ?? _rootCheck;
    emulatorChecker = emulator ?? _emulatorCheck;
    hookChecker = hook ?? _hookCheck;
    reporter = report;
  }
}
