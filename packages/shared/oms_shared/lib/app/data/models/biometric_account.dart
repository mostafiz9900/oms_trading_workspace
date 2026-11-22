/// One account with fingerprint login on this phone (secure flow).
///
/// Only the key is secret, and it lives in the Keychain / Keystore under
/// [slot]. This record is plain metadata, so the login screen can list the
/// accounts before any fingerprint prompt.
class BiometricAccount {
  const BiometricAccount({
    required this.boId,
    required this.slot,
    this.email,
    this.lastUsedAt,
  });

  /// BO id: unique per user (the login username).
  final String boId;

  /// Name of this account's key in the secure store (random, not the BO id).
  final String slot;

  /// Used to find the entry after a forgotten-password reset, which is
  /// done by email.
  final String? email;

  /// Last successful fingerprint login (ms since epoch); newest first.
  final int? lastUsedAt;

  /// Masked BO id for the account chooser, e.g. `BO ••••4321`.
  String get label {
    final id = boId.trim();
    if (id.length <= 4) return 'BO $id';
    return 'BO ••••${id.substring(id.length - 4)}';
  }

  BiometricAccount copyWith({int? lastUsedAt}) => BiometricAccount(
    boId: boId,
    slot: slot,
    email: email,
    lastUsedAt: lastUsedAt ?? this.lastUsedAt,
  );

  /// Null for a record that is not a valid account (skipped, never thrown).
  static BiometricAccount? fromJson(Object? json) {
    if (json is! Map) return null;
    final boId = json['bo_id'];
    final slot = json['slot'];
    if (boId is! String || boId.isEmpty || slot is! String || slot.isEmpty) {
      return null;
    }
    final email = json['email'];
    final lastUsedAt = json['last_used_at'];
    return BiometricAccount(
      boId: boId,
      slot: slot,
      email: email is String ? email : null,
      lastUsedAt: lastUsedAt is int ? lastUsedAt : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'bo_id': boId,
    'slot': slot,
    'email': email,
    'last_used_at': lastUsedAt,
  };
}

/// An account picked on the login screen. [account] null = the fingerprint
/// login set up before the secure flow (moved into it on first use).
class BiometricAccountChoice {
  const BiometricAccountChoice(this.account);

  final BiometricAccount? account;
}
