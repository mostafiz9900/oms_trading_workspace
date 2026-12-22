import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/core/utils/helpers/log_helper.dart';

void main() {
  const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyX2lkIjo0Mn0.abc-DEF_123';

  test('JWTs are masked anywhere in a log line', () {
    final out = redactSecrets(
      '{data: {token: {access: $jwt, refresh: $jwt}, username: client1}}',
    );
    expect(out, isNot(contains('eyJ')));
    expect(out, contains('<jwt>'));
    expect(out, contains('username: client1'), reason: 'rest kept');
  });

  test('token= in socket URLs is masked, other parameters kept', () {
    final out = redactSecrets(
      'wss://api.test/order/1201/?token=opaque123&individual_id=dev9',
    );
    expect(
      out,
      'wss://api.test/order/1201/?token=<redacted>&individual_id=dev9',
    );
  });

  test('passwords in request maps and JSON are masked', () {
    expect(
      redactSecrets(
        '{email: a@b.c, new_password: S3cret!, '
        'confirm_new_password: S3cret!}',
      ),
      isNot(contains('S3cret')),
    );
    expect(redactSecrets('{"password":"S3cret!"}'), isNot(contains('S3cret')));
    expect(
      redactSecrets('{"new_password":"my secret pass 123"}'),
      isNot(contains('secret pass')),
    );
    expect(
      redactSecrets('{password: my secret pass 123, email: a@b.c}'),
      isNot(contains('secret pass')),
    );
  });

  test('Authorization headers and biometric keys are masked', () {
    expect(
      redactSecrets('Authorization: Bearer secret-opaque-token-123'),
      isNot(contains('secret-opaque-token-123')),
    );
    expect(
      redactSecrets("body ::::::::: {'b': 'deadbeef1234567890'}"),
      isNot(contains('deadbeef1234567890')),
    );
  });

  test('ordinary text is unchanged', () {
    const line = 'Order submitted: GP BUY 100 @ 250.5 (status 200)';
    expect(redactSecrets(line), line);
  });
}
