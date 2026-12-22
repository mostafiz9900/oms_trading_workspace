// The debug logger itself; print is gated by kLOGENABLE (debug builds only).
// ignore_for_file: avoid_print

import 'package:flutter/foundation.dart';

import '../../values/app_config.dart';

String get kLOGTAG => "[${AppConfig.houseId}]";
// Logs only in debug builds; release builds skip formatting and printing.
const kLOGENABLE = kDebugMode;

void printLog(dynamic data) {
  if (kLOGENABLE) {
    print("$kLOGTAG:👍 ⚖️ ${redactSecrets(data.toString())}");
  }
}

/// Zero-cost debug logger for high-frequency hot paths (WebSocket ticks,
/// market depth, time & sales). In release builds (`kLOGENABLE == false`),
/// the closure is never invoked so string interpolation and JSON formatting
/// allocate nothing.
@pragma('vm:prefer-inline')
void debugLog(String Function() message) {
  if (kLOGENABLE) {
    printLog(message());
  }
}

final _jwt = RegExp(r'eyJ[\w-]+\.[\w-]+\.[\w-]*');
final _tokenParam = RegExp(r'([?&](?:token|access|refresh)=)[^&\s]+');
final _authorizationHeader = RegExp(
  r'(Authorization["\x27]?\s*[:=]\s*["\x27]?(?:Bearer\s+)?)[^,}&\r\n"\x27]+',
  caseSensitive: false,
);
final _passwordQuoted = RegExp(
  r'''((?:new_|confirm_new_|old_|current_)?password["']?\s*[:=]\s*)(["'])[^"']*\2''',
  caseSensitive: false,
);
final _passwordUnquoted = RegExp(
  r'((?:new_|confirm_new_|old_|current_)?password\s*[:=]\s*)[^,}&\r\n]+',
  caseSensitive: false,
);
final _biometricSecret = RegExp(
  r'''(["']?(?:b|bio_?token|device_?secreate_?id)["']?\s*[:=]\s*["']?)[^,}&\s"']+''',
  caseSensitive: false,
);

/// Masks JWTs, `token=` URL parameters, authorization headers, biometric keys,
/// and passwords, so debug / UAT logs never carry a session or credential.
String redactSecrets(String text) => text
    .replaceAll(_jwt, '<jwt>')
    .replaceAllMapped(_tokenParam, (m) => '${m[1]}<redacted>')
    .replaceAllMapped(_authorizationHeader, (m) => '${m[1]}<redacted>')
    .replaceAllMapped(_passwordQuoted, (m) => '${m[1]}${m[2]}<redacted>${m[2]}')
    .replaceAllMapped(_passwordUnquoted, (m) => '${m[1]}<redacted>')
    .replaceAllMapped(_biometricSecret, (m) => '${m[1]}<redacted>');

void printWrapped(String? text) {
  if (!kLOGENABLE) return;
  if (text == null || text.isEmpty) {
    print("⚠️ printWrapped: EMPTY OR NULL TEXT");
    return;
  }

  text = redactSecrets(text);
  const chunkSize = 800;
  final pattern = RegExp('.{1,$chunkSize}', dotAll: true);

  int index = 0;
  for (final match in pattern.allMatches(text)) {
    print("🔹 [$index] ${match.group(0)}");
    index++;
  }
}
