// Generates an obfuscated `--dart-define-from-file` JSON from a plaintext
// `env/<env>.json` profile so release `libapp.so` binaries do not expose raw
// `https://` / `wss://` endpoint strings.
//
// Usage:
//   fvm dart run packages/core/broker_config/tool/obfuscate_env.dart \
//     apps/fakhrul/env/prod.json apps/fakhrul/build/env.prod.obf.json
//
// Never prints endpoint values.
import 'dart:convert';
import 'dart:io';

import 'package:broker_config/broker_config.dart';

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln(
      'Usage: dart run obfuscate_env.dart <input-env.json> <output-obf.json>',
    );
    exit(64);
  }
  final inputFile = File(args[0]);
  final outputFile = File(args[1]);
  if (!inputFile.existsSync()) {
    stderr.writeln('Input env file not found: ${inputFile.path}');
    exit(66);
  }
  final decoded = jsonDecode(inputFile.readAsStringSync());
  if (decoded is! Map<String, dynamic>) {
    stderr.writeln('Expected JSON object in ${inputFile.path}');
    exit(65);
  }

  final obfuscated = ConfigStringCodec.obfuscateEnvMap(decoded);
  final obfuscatedCount = obfuscated.entries
      .where(
        (e) => e.value is String && ConfigStringCodec.isObfuscated(e.value),
      )
      .length;

  outputFile.parent.createSync(recursive: true);
  outputFile.writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(obfuscated)}\n',
  );
  stdout.writeln(
    'Obfuscated $obfuscatedCount endpoint key(s) -> ${outputFile.path}',
  );
}
