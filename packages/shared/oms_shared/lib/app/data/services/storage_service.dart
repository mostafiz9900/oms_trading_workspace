import 'package:flutter/foundation.dart';
import 'package:getxify/getxify.dart';
import 'package:get_storage/get_storage.dart';

import '../../core/utils/helpers/log_helper.dart';
import '../../core/values/storage.dart';
import 'secure_value_store.dart';

class StorageService extends GetxService {
  static final _box = GetStorage();

  /// Keys kept in the Keystore / Keychain instead of the plain GetStorage
  /// file. Callers use [save] / [read] / [remove] as for any other key.
  static const Set<String> secureKeys = {
    StorageConstants.token,
    StorageConstants.refreshToken,
  };

  /// Marks that [initSecure] has run once on this install (GetStorage is
  /// app-private and excluded from backups, so it dies with the install).
  static const _secureInstallKey = 'secure_session_v1_installed';

  /// Backend for [secureKeys]; tests replace it.
  @visibleForTesting
  static SecureValueStore secureStore = KeychainValueStore();

  /// In-memory copy of [secureKeys], so reads stay synchronous and cheap
  /// (the request interceptor reads the token on every call).
  static final Map<String, String> _secure = {};

  /// Secure-store writes and deletes run one after another, in call order
  /// (a `remove` followed by a `save` must never end up deleted).
  /// Null until the first write, so the chain starts in the zone that uses
  /// it (see [resetSecureCache]).
  static Future<void>? _queue;

  /// Loads the session tokens. Call once after `GetStorage.init()`, before
  /// anything reads a token.
  ///
  /// - Tokens an older version left in GetStorage move to the secure store
  ///   (the user stays logged in) and are deleted from the plain file once
  ///   the secure write succeeded.
  /// - On the first run of an install, Keychain tokens left by an earlier
  ///   install (iOS keeps them after uninstalling) are deleted, so a
  ///   reinstall never logs anyone in.
  static Future<void> initSecure() async {
    _secure.clear();
    final freshInstall = _box.read(_secureInstallKey) == null;
    for (final key in secureKeys) {
      final legacy = _box.read(key);
      if (legacy is String && legacy.isNotEmpty) {
        _secure[key] = legacy;
        try {
          await secureStore.write(key, legacy);
          await _box.remove(key);
        } catch (error) {
          // Keep the plain copy; the next start tries again.
          printLog('Secure token migration failed: $error');
        }
        continue;
      }
      try {
        if (freshInstall) {
          await secureStore.delete(key);
        } else {
          final value = await secureStore.read(key);
          if (value != null && value.isNotEmpty) _secure[key] = value;
        }
      } catch (error) {
        printLog('Secure token read failed: $error');
      }
    }
    await _scrubUserInfoTokens();
    await _box.write(_secureInstallKey, true);
  }

  /// The login profile JSON includes `token` (access + refresh). Those live
  /// only in the secure store; this key is never written to the plain file.
  static const _userInfoTokenField = 'token';

  /// Removes the token copy older versions saved inside `userInfo` (nothing
  /// reads it: every caller reads [StorageConstants.token]).
  static Future<void> _scrubUserInfoTokens() async {
    final info = _box.read(StorageConstants.userInfo);
    if (info is Map && info.containsKey(_userInfoTokenField)) {
      await _box.write(
        StorageConstants.userInfo,
        Map<String, dynamic>.from(info)..remove(_userInfoTokenField),
      );
    }
  }

  static Future<void> save(String key, dynamic value) async {
    if (secureKeys.contains(key)) {
      if (value == null || value.toString().isEmpty) {
        remove(key);
        return;
      }
      final text = value.toString();
      _secure[key] = text;
      _box.remove(key);
      await _enqueue(() => secureStore.write(key, text));
      return;
    }
    await _box.write(key, value);
  }

  // Function to retrieve a value by its key
  static Future<dynamic> read(String key) async {
    if (secureKeys.contains(key)) return _secure[key];
    return await _box.read(key);
  }

  /// Synchronous read, for values needed while a service is constructed.
  static T? readSync<T>(String key) {
    if (secureKeys.contains(key)) return _secure[key] as T?;
    return _box.read<T>(key);
  }

  // Function to remove a value by its key
  static void remove(String key) {
    if (secureKeys.contains(key)) {
      _secure.remove(key);
      _box.remove(key);
      _enqueue(() => secureStore.delete(key));
      return;
    }
    _box.remove(key);
  }

  // Save Map
  /// Plain GetStorage. For [StorageConstants.userInfo] the session tokens
  /// are left out (they are saved to the secure store separately).
  static Future<void> saveMap(String key, Map<String, dynamic> map) async {
    await _box.write(
      key,
      key == StorageConstants.userInfo
          ? (Map<String, dynamic>.from(map)..remove(_userInfoTokenField))
          : map,
    );
  }

  // Get Map
  static Map<String, dynamic>? getMap(String key) {
    return _box.read(key);
  }

  static Future<void> _enqueue(Future<void> Function() operation) {
    final next = (_queue ?? Future<void>.value()).then((_) async {
      try {
        await operation();
      } catch (error) {
        printLog('Secure storage error: $error');
      }
    });
    _queue = next;
    return next;
  }

  /// Empties the in-memory tokens and the write queue; tests call it between
  /// cases. A write queued inside one test's fake-async zone never completes
  /// once that test ends, so the next test's first secure save waited
  /// forever and the suite hung.
  @visibleForTesting
  static void resetSecureCache() {
    _secure.clear();
    _queue = null;
  }
}
