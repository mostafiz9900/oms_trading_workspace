import 'dart:io';

import 'package:get_storage/get_storage.dart';
import 'package:oms_shared/app/data/services/secure_value_store.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// Points path_provider at a temp folder so GetStorage (and StorageService)
/// work in tests exactly as on a device, and swaps the Keystore / Keychain
/// for [FakeSecureValueStore]. Call from `setUpAll`.
Future<void> initTestStorage() async {
  final dir = await Directory.systemTemp.createTemp('oms_storage_test');
  PathProviderPlatform.instance = _TempPathProvider(dir.path);
  StorageService.secureStore = FakeSecureValueStore();
  await GetStorage.init();
}

/// Empties the default GetStorage box and the session tokens between tests.
Future<void> clearTestStorage() async {
  StorageService.resetSecureCache();
  final store = StorageService.secureStore;
  if (store is FakeSecureValueStore) store.values.clear();
  await GetStorage().erase();
}

/// In-memory stand-in for the Keystore / Keychain.
class FakeSecureValueStore implements SecureValueStore {
  final Map<String, String> values = {};
  bool failWrites = false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('secure write failed');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _TempPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TempPathProvider(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}
