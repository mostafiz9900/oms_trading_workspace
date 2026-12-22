import 'dart:convert';

import 'package:getxify/getxify.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/utils/helpers/app_helper.dart';
import '../../../core/utils/helpers/log_helper.dart';
import '../../../core/values/biometric_config.dart';
import '../../../core/values/storage.dart';
import '../../../data/models/biometric_account.dart';
import '../../../data/services/biometric_key_store.dart';
import '../../../data/services/device_integrity.dart';
import '../../../data/services/storage_service.dart';

// Note: You no longer need services.dart for PlatformException. local_auth 3.0 uses LocalAuthException.

class BiometricController extends GetxController implements GetxService {
  BiometricController({BiometricKeyStore? keyStore, bool? wipeOnFreshInstall})
    : _keyStore = keyStore ?? SecureBiometricKeyStore(),
      _wipeOnFreshInstall = wipeOnFreshInstall ?? GetPlatform.isIOS;

  final LocalAuthentication _auth = LocalAuthentication();
  var isEnabled = false;
  var isAvailable = false;
  static const _storageKey = 'biometric_enabled';

  @override
  void onInit() {
    super.onInit();
    _initializeController();
    // Only a fresh install has work to do; otherwise nothing to wait for.
    if (BiometricConfig.secureMultiAccount &&
        StorageService.readSync<String>(_secureInstallKey) == null) {
      _secureReady = _prepareSecureStore();
    }
  }

  Future<void> _initializeController() async {
    await Future.wait([
      _checkBiometricAvailability(),
      isBiometricEnabled(), // Fetch saved state on startup
    ]);
  }

  Future<void> _checkBiometricAvailability() async {
    var hardwareReady = false;
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final supported = await _auth.isDeviceSupported();
      final enrolled = await _auth.getAvailableBiometrics();
      hardwareReady = canCheck && supported && enrolled.isNotEmpty;
    } catch (e) {
      printLog('Error checking biometrics: $e');
    }
    // Secure flow: never on a rooted / jailbroken phone.
    deviceCompromised =
        BiometricConfig.secureMultiAccount &&
        await DeviceIntegrity.isCompromised();
    isAvailable = hardwareReady && !deviceCompromised;
    _availabilityKnown = true;
    printLog('Biometric available: $isAvailable');
    if (deviceCompromised) _warnCompromisedOnce();
    update(); // Important: Update GetX UI after async check completes
  }

  /// Rooted (Android) / jailbroken (iOS) phone: fingerprint is off on it.
  bool deviceCompromised = false;
  bool _availabilityKnown = false;
  static const _integrityWarnedKey = 'device_integrity_warned';

  /// Tells the user once (per install) why fingerprint is off.
  void _warnCompromisedOnce() {
    if (StorageService.readSync<String>(_integrityWarnedKey) != null) return;
    if (Get.overlayContext == null) return; // no screen yet: next start
    StorageService.save(_integrityWarnedKey, 'true');
    Get.dialog<void>(
      AlertDialog(
        title: const Text('Fingerprint login is off'),
        content: const Text(compromisedMessage),
        actions: [TextButton(onPressed: Get.back, child: const Text('OK'))],
      ),
    );
  }

  static const compromisedMessage =
      'This phone appears to be rooted or jailbroken. To protect your '
      'account, fingerprint login and fingerprint confirmation are turned '
      'off on it. You can still log in with your password.';

  static const compromisedWithdrawalMessage =
      'This phone appears to be rooted or jailbroken. Withdrawals are blocked '
      'on compromised devices to protect your account.';

  /// Enable biometric
  Future<void> enableBiometric() async {
    await StorageService.save(_storageKey, 'true');
    isEnabled = true;
    update();
    printLog('Biometric enabled locally');
  }

  /// Disable biometric
  Future<void> disableBiometric() async {
    await StorageService.save(_storageKey, 'false');
    isEnabled = false;
    update();
    printLog('Biometric disabled locally');
  }

  /// User whose account the device biometric key logs into.
  static const _ownerKey = 'biometric_owner_id';

  /// Records which user biometric login belongs to (after enabling it, and
  /// after each successful biometric login, which also covers devices that
  /// enabled it before the owner was recorded). Used by the multi-account
  /// plan (.claude/tasks/plans/2026-11-22-biometric-multi-account-PLAN.md).
  Future<void> rememberOwner(int? userId) async {
    if (userId == null) return;
    await StorageService.save(_ownerKey, '$userId');
  }

  /// Biometric turned off by its owner.
  void forgetOwner() => StorageService.remove(_ownerKey);

  /// Check if biometric is enabled
  Future<bool> isBiometricEnabled() async {
    final storedValue = await StorageService.read(_storageKey);
    final enabled = storedValue == 'true';
    isEnabled = enabled;
    update();
    return enabled;
  }

  Future<bool> authenticate() async {
    if (!isAvailable) return false;
    try {
      final result = await _auth.authenticate(
        localizedReason: 'Authenticate to login',
        persistAcrossBackgrounding: true, // Replaces stickyAuth
      );
      return result;
    } on LocalAuthException catch (e) {
      // Handles local_auth specific errors (e.g., user locked out)
      printLog('Authentication LocalAuthException: ${e.code} - ${e.details}');

      if (e.code == LocalAuthExceptionCode.biometricLockout) {
        printLog('User is temporarily locked out due to too many attempts.');
      }
      return false;
    } catch (e) {
      printLog('Authentication error: $e');
      return false;
    }
  }

  // ===================================================================
  // Secure multi-account flow (BiometricConfig.secureMultiAccount)
  // ===================================================================

  final BiometricKeyStore _keyStore;
  final bool _wipeOnFreshInstall;
  Future<void>? _secureReady;

  static const _accountsKey = StorageConstants.biometricAccountsKey;
  static const _secureInstallKey = 'biometric_v2_installed';
  static const _uuid = Uuid();

  /// Accounts with fingerprint login on this phone, last used first.
  List<BiometricAccount> get accounts {
    final raw = StorageService.readSync<String>(_accountsKey);
    List<dynamic> decoded = const [];
    if (raw != null && raw.isNotEmpty) {
      try {
        final parsed = jsonDecode(raw);
        if (parsed is List) decoded = parsed;
      } catch (_) {}
    }
    final list = decoded
        .map(BiometricAccount.fromJson)
        .whereType<BiometricAccount>()
        .toList();
    list.sort((a, b) => (b.lastUsedAt ?? 0).compareTo(a.lastUsedAt ?? 0));
    return list;
  }

  BiometricAccount? accountFor(String? boId) {
    if (boId == null || boId.isEmpty) return null;
    return accounts.firstWhereOrNull((a) => a.boId == boId);
  }

  bool get hasMaxAccounts => accounts.length >= BiometricConfig.maxAccounts;

  /// Fingerprint login of the previous single-key flow, not moved yet.
  bool get hasLegacyLogin =>
      StorageService.readSync<String>(_storageKey) == 'true' &&
      (StorageService.readSync<String>(StorageConstants.deviceSecIdKey) ?? '')
          .isNotEmpty;

  /// The login screen shows the fingerprint button.
  bool get offersSecureLogin =>
      isAvailable && (accounts.isNotEmpty || hasLegacyLogin);

  /// iOS keeps Keychain items after the app is uninstalled. On the first run
  /// of an install (no marker in app storage) drop keys left by an earlier
  /// install, so they can't log anyone in.
  Future<void> _prepareSecureStore() async {
    if (_wipeOnFreshInstall) await _keyStore.wipe();
    await StorageService.save(_secureInstallKey, 'true');
  }

  Future<void> _ready() => _secureReady ?? Future<void>.value();

  /// Puts [key] behind the fingerprint (one prompt) in a new slot and
  /// returns the slot. Throws [BiometricException].
  Future<String> storeKey(String key, {required String reason}) async {
    await _ready();
    final slot = 'bio_${_uuid.v4()}';
    await _keyStore.write(slot, key, reason: reason);
    return slot;
  }

  /// One fingerprint prompt (e.g. before turning fingerprint login off).
  /// Throws [BiometricException].
  Future<void> confirmUser({required String reason}) =>
      _keyStore.confirm(reason: reason);

  /// Saves (or replaces, same BO id) an account's record.
  Future<void> saveAccount(BiometricAccount account) async {
    final list = accounts.where((a) => a.boId != account.boId).toList()
      ..add(account);
    await _saveAccounts(list);
  }

  /// The account's key after one fingerprint prompt. Null when the key is
  /// gone (fingerprints changed or app reinstalled); the record is removed.
  /// Throws [BiometricException].
  Future<String?> keyFor(
    BiometricAccount account, {
    required String reason,
  }) async {
    await _ready();
    final key = await _keyStore.read(account.slot, reason: reason);
    if (key == null || key.isEmpty) {
      await removeAccount(account.boId);
      return null;
    }
    return key;
  }

  Future<void> markUsed(String boId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _saveAccounts([
      for (final a in accounts)
        a.boId == boId ? a.copyWith(lastUsedAt: now) : a,
    ]);
  }

  /// Deletes a stored key slot (used when rolling back a failed registration).
  Future<void> deleteKey(String slot) async {
    await _ready();
    await _keyStore.delete(slot);
  }

  /// Fingerprint login of this account no longer offered on this phone,
  /// and its hardware-backed key slot is removed from Keychain/Keystore.
  Future<void> removeAccount(String boId) async {
    final removed = accounts.where((a) => a.boId == boId).toList();
    await _saveAccounts(accounts.where((a) => a.boId != boId).toList());
    for (final a in removed) {
      await _keyStore.delete(a.slot);
    }
  }

  /// After a forgotten-password reset (done by email).
  Future<void> removeByEmail(String? email) async {
    final target = email?.trim().toLowerCase();
    if (target == null || target.isEmpty) return;
    final removed = accounts
        .where((a) => (a.email ?? '').trim().toLowerCase() == target)
        .toList();
    await _saveAccounts(
      accounts
          .where((a) => (a.email ?? '').trim().toLowerCase() != target)
          .toList(),
    );
    for (final a in removed) {
      await _keyStore.delete(a.slot);
    }
  }

  /// Key of the previous flow (plain storage), for the one-time move.
  String? get legacyKey =>
      StorageService.readSync<String>(StorageConstants.deviceSecIdKey);

  /// The previous flow's login worked: keep it as a secure account and
  /// delete the plain-storage key.
  Future<void> adoptLegacy(BiometricAccount account) async {
    await saveAccount(account);
    await clearLegacyLogin();
  }

  /// Drops any un-migrated legacy single-key biometric login (for example after
  /// a password change or reset). When [onlyIfOwnerId] is supplied and a
  /// different legacy owner is recorded, the other account's key is left alone.
  Future<void> clearLegacyLogin({int? onlyIfOwnerId}) async {
    if (!hasLegacyLogin) return;
    if (onlyIfOwnerId != null) {
      final recordedOwner = StorageService.readSync<String>(_ownerKey);
      if (recordedOwner != null &&
          recordedOwner.isNotEmpty &&
          recordedOwner != '$onlyIfOwnerId') {
        return;
      }
    }
    StorageService.remove(StorageConstants.deviceSecIdKey);
    StorageService.remove(_ownerKey);
    await StorageService.save(_storageKey, 'false');
    isEnabled = false;
    update();
  }

  Future<void> _saveAccounts(List<BiometricAccount> list) async {
    await StorageService.save(
      _accountsKey,
      jsonEncode([for (final a in list) a.toJson()]),
    );
    update();
  }

  // ---- Fingerprint confirmation of sensitive actions ----

  DateTime? _lastSensitiveConfirm;

  /// Clock; tests replace it.
  @visibleForTesting
  DateTime Function() now = DateTime.now;

  /// Asks for a fingerprint before a sensitive action (withdrawal request).
  /// True = go ahead. Not asked again within
  /// [BiometricConfig.sensitiveConfirmWindow].
  ///
  /// - Rooted / jailbroken / hooked devices: fail closed (`false`) with a
  ///   security warning so compromised devices cannot bypass step-up checks.
  /// - Non-compromised devices without biometric hardware/enrollment: allowed
  ///   so users without fingerprint sensors can still submit withdrawals.
  /// - Cancel → false silently; other failures → false with a message.
  Future<bool> confirmSensitive({required String reason}) async {
    if (!BiometricConfig.secureMultiAccount) return true;
    if (!_availabilityKnown) await _checkBiometricAvailability();
    if (deviceCompromised) {
      if (Get.overlayContext != null) {
        Helpers.snackbarForErorr2(
          titleText: 'Security Restriction',
          bodyText: compromisedWithdrawalMessage,
        );
      }
      return false;
    }
    if (!isAvailable) return true;
    final last = _lastSensitiveConfirm;
    if (last != null &&
        now().difference(last) < BiometricConfig.sensitiveConfirmWindow) {
      return true;
    }
    try {
      await _keyStore.confirm(reason: reason);
    } on BiometricException catch (e) {
      // Biometrics went away meanwhile: nothing to confirm with.
      if (e.failure == BiometricFailure.notAvailable ||
          e.failure == BiometricFailure.notEnrolled) {
        return true;
      }
      showFailure(e.failure);
      return false;
    }
    _lastSensitiveConfirm = now();
    return true;
  }

  /// Logout: the next user starts without a recent confirmation.
  void clearSensitiveConfirm() => _lastSensitiveConfirm = null;

  /// What the user is told when a fingerprint step fails; null = nothing
  /// (they cancelled it themselves).
  static String? messageFor(BiometricFailure failure) {
    switch (failure) {
      case BiometricFailure.cancelled:
        return null;
      case BiometricFailure.lockout:
        return 'Too many attempts. Try again later or log in with your '
            'password.';
      case BiometricFailure.notEnrolled:
        return 'Set up a fingerprint or Face ID in your phone settings first.';
      case BiometricFailure.notAvailable:
        return 'Fingerprint login is not available on this phone. Log in '
            'with your password.';
      case BiometricFailure.failed:
        return 'Fingerprint not recognised. Try again or log in with your '
            'password.';
    }
  }

  void showFailure(BiometricFailure failure) {
    final message = messageFor(failure);
    if (message != null) Helpers.snackbarForErorr2(bodyText: message);
  }
}
