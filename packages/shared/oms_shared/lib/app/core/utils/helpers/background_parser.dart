import 'dart:isolate';

import 'package:flutter/foundation.dart';

/// Runs [parser] on a background [Isolate] when [shouldOffload] is `true`,
/// avoiding main-thread frame drops when decoding/sorting large JSON payloads
/// (historical price tables, index chart arrays, large market snapshots).
///
/// For small payloads, executes directly on the calling isolate to avoid
/// isolate spawn/message-passing overhead. On web (where `dart:isolate` is
/// unavailable), always runs inline.
Future<R> runBackgroundParse<T, R>(
  R Function(T input) parser,
  T input, {
  required bool shouldOffload,
}) async {
  if (!shouldOffload || kIsWeb) {
    return parser(input);
  }
  return Isolate.run(() => parser(input));
}
