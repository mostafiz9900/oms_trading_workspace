import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where [StorageService] keeps its secret values (the session tokens).
abstract class SecureValueStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}

/// Android Keystore-backed encrypted storage / iOS Keychain.
///
/// - Own namespace / Keychain account, separate from the biometric keys
///   (`oms_biometric_v2`), so wiping one never touches the other.
/// - iOS: `first_unlock_this_device`: readable after the first unlock since
///   boot (token refresh can run while the screen is locked), never synced
///   to iCloud and never restored to another device.
/// - No user-presence prompt: tokens are read on every API call.
class KeychainValueStore implements SecureValueStore {
  KeychainValueStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _namespace = 'oms_session_v1';

  static const _android = AndroidOptions(storageNamespace: _namespace);

  static const _ios = IOSOptions(
    accountName: _namespace,
    accessibility: KeychainAccessibility.first_unlock_this_device,
  );

  @override
  Future<String?> read(String key) =>
      _storage.read(key: key, aOptions: _android, iOptions: _ios);

  @override
  Future<void> write(String key, String value) => _storage.write(
    key: key,
    value: value,
    aOptions: _android,
    iOptions: _ios,
  );

  @override
  Future<void> delete(String key) =>
      _storage.delete(key: key, aOptions: _android, iOptions: _ios);
}
