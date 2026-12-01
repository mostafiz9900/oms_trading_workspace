// The debug logger itself; print is gated by kLOGENABLE (debug builds only).
// ignore_for_file: avoid_print

import 'package:flutter/foundation.dart';

import '../../values/app_config.dart';

String get kLOGTAG => "[${AppConfig.houseId}]";
// Logs only in debug builds; release builds skip formatting and printing.
const kLOGENABLE = kDebugMode;

void printLog(dynamic data) {
  if (kLOGENABLE) {
    print("$kLOGTAG:👍 ⚖️ ${data.toString()}");
  }
}

void printWrapped(String? text) {
  if (!kLOGENABLE) return;
  if (text == null || text.isEmpty) {
    print("⚠️ printWrapped: EMPTY OR NULL TEXT");
    return;
  }

  const chunkSize = 800;
  final pattern = RegExp('.{1,$chunkSize}', dotAll: true);

  int index = 0;
  for (final match in pattern.allMatches(text)) {
    print("🔹 [$index] ${match.group(0)}");
    index++;
  }
}
