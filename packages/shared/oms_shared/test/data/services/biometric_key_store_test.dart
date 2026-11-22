import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:oms_shared/app/data/services/biometric_key_store.dart';

BiometricFailure _map(Object error) =>
    SecureBiometricKeyStore.mapError(error).failure;

/// Plugin errors → what the user is told. Cancelling must never look like
/// a failure.
void main() {
  group('Android (BiometricPrompt codes in the Keystore error)', () {
    PlatformException android(int code) => PlatformException(
      code: 'Exception encountered',
      message: 'Biometric authentication error [$code]: something',
    );

    test('user / system cancel and the Cancel button', () {
      for (final code in [5, 10, 13]) {
        expect(
          _map(android(code)),
          BiometricFailure.cancelled,
          reason: '$code',
        );
      }
    });
    test('lockout (temporary and permanent)', () {
      expect(_map(android(7)), BiometricFailure.lockout);
      expect(_map(android(9)), BiometricFailure.lockout);
    });
    test('nothing enrolled', () {
      expect(_map(android(11)), BiometricFailure.notEnrolled);
      expect(
        _map(
          PlatformException(
            code: 'Exception encountered',
            message: 'BIOMETRIC_UNAVAILABLE: Biometric enforcement enabled',
          ),
        ),
        BiometricFailure.notEnrolled,
      );
    });
    test('no hardware', () {
      expect(_map(android(12)), BiometricFailure.notAvailable);
      expect(_map(android(1)), BiometricFailure.notAvailable);
    });
  });

  group('iOS (Keychain OSStatus in details)', () {
    PlatformException ios(int status) => PlatformException(
      code: 'Unexpected security result code',
      message: 'Code: $status',
      details: status,
    );

    test('cancel', () => expect(_map(ios(-128)), BiometricFailure.cancelled));
    test(
      'auth failed',
      () => expect(_map(ios(-25293)), BiometricFailure.lockout),
    );
    test(
      'interaction not allowed',
      () => expect(_map(ios(-25308)), BiometricFailure.notAvailable),
    );
  });

  group('local_auth', () {
    BiometricFailure la(LocalAuthExceptionCode code) =>
        _map(LocalAuthException(code: code));

    test('cancel-like codes', () {
      expect(
        la(LocalAuthExceptionCode.userCanceled),
        BiometricFailure.cancelled,
      );
      expect(
        la(LocalAuthExceptionCode.systemCanceled),
        BiometricFailure.cancelled,
      );
      expect(la(LocalAuthExceptionCode.timeout), BiometricFailure.cancelled);
    });
    test('lockout', () {
      expect(
        la(LocalAuthExceptionCode.biometricLockout),
        BiometricFailure.lockout,
      );
      expect(
        la(LocalAuthExceptionCode.temporaryLockout),
        BiometricFailure.lockout,
      );
    });
    test('not enrolled / no hardware', () {
      expect(
        la(LocalAuthExceptionCode.noBiometricsEnrolled),
        BiometricFailure.notEnrolled,
      );
      expect(
        la(LocalAuthExceptionCode.noBiometricHardware),
        BiometricFailure.notAvailable,
      );
    });
  });

  test('unknown errors are a plain failure', () {
    expect(_map(StateError('x')), BiometricFailure.failed);
    expect(
      _map(PlatformException(code: 'other', message: 'boom')),
      BiometricFailure.failed,
    );
  });
}
