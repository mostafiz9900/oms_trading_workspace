import 'dart:convert';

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
    StorageConstants.deviceSecIdKey,
    StorageConstants.biometricAccountsKey,
  };

  /// Maps kept in the secure store as JSON (OWASP M-1: the login profile
  /// holds email, BO id, investor code). Use [saveMap] / [getMap] / [remove].
  static const Set<String> secureMapKeys = {StorageConstants.userInfo};

  /// In-memory copy of [secureMapKeys] (reads stay synchronous).
  static final Map<String, Map<String, dynamic>> _secureMaps = {};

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
      final String? legacyText = legacy is String && legacy.isNotEmpty
          ? legacy
          : (legacy is List && legacy.isNotEmpty ? jsonEncode(legacy) : null);
      if (legacyText != null) {
        _secure[key] = legacyText;
        try {
          await secureStore.write(key, legacyText);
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
    _secureMaps.clear();
    for (final key in secureMapKeys) {
      await _loadSecureMap(key, freshInstall);
    }
    await _box.write(_secureInstallKey, true);
  }

  /// Loads one of [secureMapKeys]. A plain copy (written by an older version)
  /// is moved to the secure store and removed from plain storage so PII never
  /// persists unencrypted on disk (OWASP MASVS-STORAGE SEC-M2).
  static Future<void> _loadSecureMap(String key, bool freshInstall) async {
    final plain = _box.read(key);
    if (plain is Map) {
      final clean = _withoutTokens(key, plain);
      _secureMaps[key] = clean;
      await _box.remove(key);
      try {
        await secureStore.write(key, jsonEncode(clean));
      } catch (error) {
        // Keep in memory for this session only; never write PII back to plain storage.
        printLog('Secure profile migration failed: $error');
      }
      return;
    }
    try {
      if (freshInstall) {
        await secureStore.delete(key);
        return;
      }
      final json = await secureStore.read(key);
      if (json == null || json.isEmpty) return;
      final decoded = jsonDecode(json);
      if (decoded is Map) _secureMaps[key] = Map<String, dynamic>.from(decoded);
    } catch (error) {
      printLog('Secure profile read failed: $error');
    }
  }

  /// The login profile JSON includes `token` (access + refresh). Those live
  /// only in the secure store; this key is never written to the plain file.
  static const _userInfoTokenField = 'token';

  /// [map] without the session tokens when [key] is `userInfo` (older
  /// versions saved them inside it; every caller reads [StorageConstants.token]).
  static Map<String, dynamic> _withoutTokens(String key, Map map) {
    final copy = Map<String, dynamic>.from(map);
    if (key == StorageConstants.userInfo) copy.remove(_userInfoTokenField);
    return copy;
  }

  static Future<void> save(String key, dynamic value) async {
    if (secureMapKeys.contains(key)) {
      if (value is Map) return saveMap(key, Map<String, dynamic>.from(value));
      if (value != null) throw ArgumentError.value(value, key, 'Must be a Map');
      remove(key);
      return;
    }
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
    if (secureMapKeys.contains(key)) return _secureMaps[key];
    return await _box.read(key);
  }

  /// Synchronous read, for values needed while a service is constructed.
  static T? readSync<T>(String key) {
    if (secureKeys.contains(key)) return _secure[key] as T?;
    if (secureMapKeys.contains(key)) return _secureMaps[key] as T?;
    return _box.read<T>(key);
  }

  // Function to remove a value by its key
  static void remove(String key) {
    if (secureMapKeys.contains(key)) {
      _secureMaps.remove(key);
      _box.remove(key);
      _enqueue(() async {
        await secureStore.delete(key);
        await _box.remove(key);
      });
      return;
    }
    if (secureKeys.contains(key)) {
      _secure.remove(key);
      _box.remove(key);
      _enqueue(() => secureStore.delete(key));
      return;
    }
    _box.remove(key);
  }

  /// [secureMapKeys] go to the secure store (`userInfo` without the session
  /// tokens, which are saved separately); other keys to plain GetStorage.
  /// If the secure write fails, the sanitized profile remains in memory for
  /// the active session and is never written back to plain GetStorage.
  static Future<void> saveMap(String key, Map<String, dynamic> map) async {
    if (!secureMapKeys.contains(key)) {
      await _box.write(key, map);
      return;
    }
    final clean = _withoutTokens(key, map);
    _secureMaps[key] = clean;
    await _enqueue(() async {
      await _box.remove(key);
      await secureStore.write(key, jsonEncode(clean));
    });
  }

  static Map<String, dynamic>? getMap(String key) {
    if (secureMapKeys.contains(key)) return _secureMaps[key];
    return _box.read(key);
  }

  static Future<void> _enqueue(Future<void> Function() operation) {
    final previous = _queue;
    Future<void> run() async {
      try {
        await operation();
      } catch (error) {
        printLog('Secure storage error: $error');
      }
    }

    // Start directly in the current zone when idle so a completed Future from
    // an earlier zone (e.g. test setUp vs FakeAsync) cannot stall later work.
    late final Future<void> next;
    next = (previous == null ? run() : previous.then((_) => run())).whenComplete(
      () {
        if (identical(_queue, next)) _queue = null;
      },
    );
    _queue = next;
    return next;
  }

  /// Waits for every queued secure-store write/delete to finish on disk.
  /// Call after removing session tokens on logout so Keychain/Keystore deletes
  /// complete before the route transitions or the OS suspends the app.
  static Future<void> flushSecureQueue() async {
    final pending = _queue;
    if (pending != null) await pending;
  }

  /// Empties the in-memory tokens and the write queue; tests call it between
  /// cases. A write queued inside one test's fake-async zone never completes
  /// once that test ends, so the next test's first secure save waited
  /// forever and the suite hung.
  @visibleForTesting
  static void resetSecureCache() {
    _secure.clear();
    _secureMaps.clear();
    _queue = null;
  }
}
