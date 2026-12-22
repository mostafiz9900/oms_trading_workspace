import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:getxify/getxify.dart';
import 'package:local_auth/local_auth.dart';

import '../../core/utils/helpers/log_helper.dart';

/// Why a fingerprint step did not complete.
enum BiometricFailure {
  /// The user closed the prompt. Show nothing.
  cancelled,

  /// Too many attempts; the OS has locked biometrics for now.
  lockout,

  /// No fingerprint / Face ID enrolled (or no screen lock).
  notEnrolled,

  /// No usable biometric hardware, or not supported on this OS version.
  notAvailable,

  /// Anything else.
  failed,
}

class BiometricException implements Exception {
  const BiometricException(this.failure, [this.detail]);

  final BiometricFailure failure;
  final String? detail;

  @override
  String toString() => 'BiometricException($failure, $detail)';
}

/// Keeps each account's biometric key behind the phone's fingerprint.
///
/// [read] and [write] each show exactly one fingerprint / Face ID prompt
/// and throw [BiometricException] when it does not succeed.
abstract class BiometricKeyStore {
  /// The key in [slot], or null when it is gone: the enrolled fingerprints
  /// changed (the OS invalidated the key) or the app was reinstalled.
  Future<String?> read(String slot, {required String reason});

  Future<void> write(String slot, String value, {required String reason});

  /// One fingerprint prompt without touching any key (e.g. before turning
  /// fingerprint login off). Throws [BiometricException].
  Future<void> confirm({required String reason});

  /// Deletes a single account's key without prompting. Used when removing an
  /// account or rolling back a failed server registration.
  Future<void> delete(String slot);

  /// Removes every key without a prompt. Used only on iOS after a reinstall
  /// (the Keychain survives uninstalling; the Android Keystore does not).
  Future<void> wipe();
}

/// Android Keystore / iOS Keychain implementation.
///
/// - Android: AES key with `setUserAuthenticationRequired(true)` and
///   `setInvalidatedByBiometricEnrollment(true)`, strong (class 3)
///   biometrics only, own storage namespace, and
///   `requireBiometricsPerOperation`: the Keystore prompts on every read and
///   write and never keeps the unlocked key in memory.
/// - iOS: Keychain item `WhenPasscodeSetThisDeviceOnly` with
///   `biometryCurrentSet`: the OS prompts on every read, the item never
///   leaves the device (no backup / iCloud) and dies with an enrollment
///   change. Writes do not prompt, so they are gated with local_auth.
class SecureBiometricKeyStore implements BiometricKeyStore {
  SecureBiometricKeyStore({
    FlutterSecureStorage? storage,
    LocalAuthentication? auth,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _auth = auth ?? LocalAuthentication();

  final FlutterSecureStorage _storage;
  final LocalAuthentication _auth;

  static const _namespace = 'oms_biometric_v2';

  static const _android = AndroidOptions.biometric(
    enforceBiometrics: true,
    requireBiometricsPerOperation: true,
    biometricType: AndroidBiometricType.strongBiometricOnly,
    storageNamespace: _namespace,
    biometricPromptTitle: 'Fingerprint login',
    biometricPromptSubtitle: 'Confirm it is you',
    biometricPromptNegativeButton: 'Cancel',
  );

  static const _ios = IOSOptions(
    accountName: _namespace,
    accessibility: KeychainAccessibility.passcode,
    accessControlFlags: [AccessControlFlag.biometryCurrentSet],
  );

  @override
  Future<String?> read(String slot, {required String reason}) async {
    try {
      // Android and iOS both prompt inside the read.
      return await _storage.read(key: slot, aOptions: _android, iOptions: _ios);
    } catch (error) {
      throw mapError(error);
    }
  }

  @override
  Future<void> write(
    String slot,
    String value, {
    required String reason,
  }) async {
    try {
      // iOS Keychain writes do not prompt: check the fingerprint first.
      // Android prompts inside the write.
      if (!GetPlatform.isAndroid) await _confirmWithLocalAuth(reason);
      await _storage.write(
        key: slot,
        value: value,
        aOptions: _android,
        iOptions: _ios,
      );
    } catch (error) {
      throw mapError(error);
    }
  }

  @override
  Future<void> confirm({required String reason}) async {
    try {
      await _confirmWithLocalAuth(reason);
    } catch (error) {
      throw mapError(error);
    }
  }

  @override
  Future<void> delete(String slot) async {
    try {
      await _storage.delete(key: slot, aOptions: _android, iOptions: _ios);
    } catch (error) {
      printLog('Biometric key delete failed: $error');
    }
  }

  @override
  Future<void> wipe() async {
    try {
      await _storage.deleteAll(iOptions: _ios);
    } catch (error) {
      printLog('Biometric key wipe failed: $error');
    }
  }

  Future<void> _confirmWithLocalAuth(String reason) async {
    final ok = await _auth.authenticate(
      localizedReason: reason,
      biometricOnly: true,
      persistAcrossBackgrounding: true,
    );
    if (!ok) throw const BiometricException(BiometricFailure.failed);
  }

  /// Maps plugin errors (local_auth, Android BiometricPrompt / Keystore,
  /// iOS Keychain OSStatus) to one [BiometricException].
  static BiometricException mapError(Object error) {
    if (error is BiometricException) return error;
    if (error is LocalAuthException) {
      return BiometricException(_fromLocalAuth(error.code), error.description);
    }
    if (error is PlatformException) {
      final message = '${error.message ?? ''} ${error.details ?? ''}';
      // Android: "Biometric authentication error [10]: ..."
      final androidCode = RegExp(r'Biometric authentication error \[(\d+)\]')
          .firstMatch(message);
      if (androidCode != null) {
        return BiometricException(
          _fromAndroidPrompt(int.parse(androidCode.group(1)!)),
          message,
        );
      }
      if (message.contains('BIOMETRIC_UNAVAILABLE')) {
        return BiometricException(BiometricFailure.notEnrolled, message);
      }
      // iOS: OSStatus in details.
      final status = error.details is int
          ? error.details as int
          : int.tryParse('${error.details}');
      switch (status) {
        case -128: // errSecUserCanceled
          return BiometricException(BiometricFailure.cancelled, message);
        case -25293: // errSecAuthFailed
          return BiometricException(BiometricFailure.lockout, message);
        case -25308: // errSecInteractionNotAllowed
        case -34018: // errSecMissingEntitlement
          return BiometricException(BiometricFailure.notAvailable, message);
      }
      return BiometricException(BiometricFailure.failed, message);
    }
    return BiometricException(BiometricFailure.failed, '$error');
  }

  static BiometricFailure _fromLocalAuth(LocalAuthExceptionCode code) {
    switch (code) {
      case LocalAuthExceptionCode.userCanceled:
      case LocalAuthExceptionCode.systemCanceled:
      case LocalAuthExceptionCode.timeout:
      case LocalAuthExceptionCode.userRequestedFallback:
      case LocalAuthExceptionCode.authInProgress: // a prompt is already open
        return BiometricFailure.cancelled;
      case LocalAuthExceptionCode.biometricLockout:
      case LocalAuthExceptionCode.temporaryLockout:
        return BiometricFailure.lockout;
      case LocalAuthExceptionCode.noBiometricsEnrolled:
      case LocalAuthExceptionCode.noCredentialsSet:
        return BiometricFailure.notEnrolled;
      case LocalAuthExceptionCode.noBiometricHardware:
      case LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable:
      case LocalAuthExceptionCode.uiUnavailable:
        return BiometricFailure.notAvailable;
      default:
        return BiometricFailure.failed;
    }
  }

  /// android.hardware.biometrics.BiometricPrompt error codes.
  static BiometricFailure _fromAndroidPrompt(int code) {
    switch (code) {
      case 5: // BIOMETRIC_ERROR_CANCELED
      case 10: // BIOMETRIC_ERROR_USER_CANCELED
      case 13: // BIOMETRIC_ERROR_NEGATIVE_BUTTON
        return BiometricFailure.cancelled;
      case 7: // BIOMETRIC_ERROR_LOCKOUT
      case 9: // BIOMETRIC_ERROR_LOCKOUT_PERMANENT
        return BiometricFailure.lockout;
      case 11: // BIOMETRIC_ERROR_NO_BIOMETRICS
      case 14: // BIOMETRIC_ERROR_NO_DEVICE_CREDENTIAL
        return BiometricFailure.notEnrolled;
      case 1: // BIOMETRIC_ERROR_HW_UNAVAILABLE
      case 12: // BIOMETRIC_ERROR_HW_NOT_PRESENT
      case 15: // BIOMETRIC_ERROR_SECURITY_UPDATE_REQUIRED
        return BiometricFailure.notAvailable;
      default:
        return BiometricFailure.failed;
    }
  }
}
