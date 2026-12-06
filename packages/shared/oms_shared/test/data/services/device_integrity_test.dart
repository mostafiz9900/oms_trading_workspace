import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/data/services/device_integrity.dart';

void main() {
  late List<Object> reported;

  void setUpChecks({
    bool rooted = false,
    bool emulator = false,
    bool hooked = false,
  }) {
    reported = [];
    DeviceIntegrity.reset(
      check: () async => rooted,
      emulator: () async => emulator,
      hook: () async => hooked,
      report: (error, stack, {required fatal}) {
        expect(fatal, isFalse);
        reported.add(error);
      },
    );
  }

  tearDown(DeviceIntegrity.reset);

  test('clean phone: nothing limited, nothing reported', () async {
    setUpChecks();
    expect(await DeviceIntegrity.isCompromised(), isFalse);
    expect(reported, isEmpty);
  });

  test('hooking tool: fingerprint features limited and reported', () async {
    setUpChecks(hooked: true);
    expect(await DeviceIntegrity.isCompromised(), isTrue);
    expect(reported.single.toString(), contains('hooking_tool'));
  });

  test('emulator: reported only, never limited or blocked', () async {
    setUpChecks(emulator: true);
    expect(await DeviceIntegrity.isCompromised(), isFalse);
    expect(reported.single.toString(), contains('emulator'));
  });

  test('rooted: limited, reported once per run however often asked', () async {
    setUpChecks(rooted: true);
    expect(await DeviceIntegrity.isCompromised(), isTrue);
    expect(await DeviceIntegrity.isCompromised(), isTrue);
    await DeviceIntegrity.report();
    expect(reported, hasLength(1));
  });

  test('a check that throws counts as nothing found', () async {
    reported = [];
    DeviceIntegrity.reset(
      check: () async => false,
      emulator: () async => throw Exception('plugin'),
      hook: () async => throw Exception('proc'),
      report: (error, stack, {required fatal}) => reported.add(error),
    );
    expect(await DeviceIntegrity.isCompromised(), isFalse);
    expect(reported, isEmpty);
  });

  test('Frida in the process maps is recognised, normal libraries are not', () {
    const frida =
        '7f1c2000-7f1c3000 r-xp 00000000 fd:00 123 '
        '/data/local/tmp/re.frida.server/frida-agent-64.so';
    const normal =
        '7f1c2000-7f1c3000 r-xp 00000000 fd:00 123 '
        '/data/app/com.house.app/lib/arm64/libflutter.so';
    expect(DeviceIntegrity.hookSignature.hasMatch(frida), isTrue);
    expect(DeviceIntegrity.hookSignature.hasMatch(normal), isFalse);
  });
}
