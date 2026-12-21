/// Switch between the two biometric (fingerprint / Face ID) login flows.
///
/// - `true`: secure multi-account login. Each account on the phone has its
///   own key, kept in the Android Keystore / iOS Keychain and readable only
///   after a fingerprint (or Face ID) of the currently enrolled set. Up to
///   [maxAccounts] accounts, chosen on the login screen.
/// - `false`: the previous single-key flow, unchanged (key in GetStorage,
///   one account per phone).
///
/// Plan: .claude/tasks/plans/2026-11-22-biometric-multi-account-PLAN.md
class BiometricConfig {
  BiometricConfig._();

  /// Not `const` so tests can run both flows; the app never changes it.
  static bool secureMultiAccount = true;

  /// Accounts with fingerprint login on one phone.
  static const int maxAccounts = 3;

  /// After a fingerprint confirmation for a sensitive action (withdrawal
  /// request), further ones within this time are not asked again.
  static const Duration sensitiveConfirmWindow = Duration(minutes: 5);
}
