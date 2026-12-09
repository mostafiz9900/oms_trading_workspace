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
final _password = RegExp(
  r'''(password["']?\s*[:=]\s*["']?)[^,}&\s"']+''',
  caseSensitive: false,
);

/// Masks JWTs, `token=` URL parameters and passwords, so debug / UAT logs
/// (shared with the team, attached to tickets) never carry a session.
String redactSecrets(String text) => text
    .replaceAll(_jwt, '<jwt>')
    .replaceAllMapped(_tokenParam, (m) => '${m[1]}<redacted>')
    .replaceAllMapped(_password, (m) => '${m[1]}<redacted>');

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
