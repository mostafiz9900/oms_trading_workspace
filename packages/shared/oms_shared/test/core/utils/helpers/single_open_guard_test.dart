import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/core/utils/helpers/single_open_guard.dart';

void main() {
  test('fast repeated calls open once until the first one is closed', () async {
    final guard = SingleOpenGuard();
    final screen = Completer<String?>(); // the pushed screen, still open
    var opened = 0;
    Future<String?> open() {
      opened++;
      return screen.future;
    }

    final first = guard.run(open);
    final second = guard.run(open); // tapped again while it is open
    final third = guard.run(open);

    expect(await second, isNull);
    expect(await third, isNull);
    expect(opened, 1);
    expect(guard.isBusy, isTrue);

    screen.complete('GP'); // screen closed with a result
    expect(await first, 'GP');
    expect(guard.isBusy, isFalse);

    await guard.run(() async => 'again');
    expect(opened, 1, reason: 'the next open uses its own callback');
  });

  test('released also when opening throws', () async {
    final guard = SingleOpenGuard();

    await expectLater(
      guard.run<String>(() async => throw StateError('x')),
      throwsStateError,
    );

    expect(guard.isBusy, isFalse);
    expect(await guard.run(() async => 'ok'), 'ok');
  });
}
