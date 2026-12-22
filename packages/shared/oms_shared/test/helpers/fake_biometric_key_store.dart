import 'package:oms_shared/app/data/services/biometric_key_store.dart';

/// In-memory [BiometricKeyStore]. Set [failNext] to make the next
/// read / write / confirm fail the way a fingerprint prompt does.
class FakeBiometricKeyStore implements BiometricKeyStore {
  final keys = <String, String>{};
  final prompts = <String>[];
  BiometricFailure? failNext;
  int wipes = 0;

  void _prompt(String what) {
    prompts.add(what);
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw BiometricException(failure);
    }
  }

  @override
  Future<String?> read(String slot, {required String reason}) async {
    _prompt('read');
    return keys[slot];
  }

  @override
  Future<void> write(
    String slot,
    String value, {
    required String reason,
  }) async {
    _prompt('write');
    keys[slot] = value;
  }

  @override
  Future<void> confirm({required String reason}) async => _prompt('confirm');

  @override
  Future<void> delete(String slot) async {
    keys.remove(slot);
  }

  @override
  Future<void> wipe() async {
    wipes++;
    keys.clear();
  }
}
