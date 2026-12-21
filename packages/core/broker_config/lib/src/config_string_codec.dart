import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Compile-time string obfuscation codec for broker endpoint configuration.
///
/// Flutter's `--obfuscate` flag strips Dart symbol names but leaves string
/// literals (such as `https://` and `wss://` endpoints passed through
/// `--dart-define-from-file`) in plaintext inside `libapp.so`.
///
/// Release builds run `packages/core/broker_config/tool/obfuscate_env.dart`
/// to rewrite endpoint strings into `obf1:<base64url>` tokens before compiling,
/// and [BrokerHouseConfig.load] decodes them back in memory at startup.
/// Plaintext strings pass through [decode] untouched, keeping local runs,
/// tests, `make validate`, and `make check-pins` unchanged.
abstract final class ConfigStringCodec {
  static const String prefix = 'obf1:';
  static const int _nonceLength = 8;

  // Split across code units so no recognizable single marker appears verbatim.
  static const List<int> _pepper = <int>[
    0x6f, 0x39, 0x8b, 0x41, 0xd4, 0x2c, 0x97, 0xe5,
    0x1a, 0x73, 0xc8, 0x56, 0x0f, 0xb2, 0x4d, 0x83,
  ];

  /// Endpoint and URL environment keys obfuscated for release builds.
  static const Set<String> sensitiveKeys = <String>{
    'OMS_API_BASE_URL',
    'OMS_API_CHART_BASE_URL',
    'OMS_API_ITCH_BASE_URL',
    'OMS_SOCKET_BASE_URL',
    'OMS_SOCKET_MARKET_URL',
    'OMS_SOCKET_NEWS_URL',
    'OMS_SOCKET_INDEX_URL',
    'OMS_SOCKET_MARKET_DEPTH_URL',
    'OMS_SOCKET_NEWS_TIME_SALES_URL',
    'OMS_CSE_SOCKET_MARKET_URL',
    'OMS_CSE_SOCKET_INDEX_URL',
    'OMS_CSE_SOCKET_MARKET_DEPTH_URL',
    'OMS_CSE_SOCKET_NEWS_TIME_SALES_URL',
    'OMS_CONTRACT_URL',
  };

  /// Returns true when [value] carries the obfuscated token prefix.
  static bool isObfuscated(String value) => value.startsWith(prefix);

  /// Encodes [plain] with a random 8-byte nonce bound to [salt].
  static String encode(String plain, {required String salt, Random? random}) {
    if (plain.isEmpty || isObfuscated(plain)) return plain;
    final rng = random ?? Random.secure();
    final nonce = Uint8List(_nonceLength);
    for (var i = 0; i < _nonceLength; i++) {
      nonce[i] = rng.nextInt(256);
    }
    final plainBytes = utf8.encode(plain);
    final keystream = _deriveKeystream(
      length: plainBytes.length,
      nonce: nonce,
      salt: salt,
    );
    final out = Uint8List(_nonceLength + plainBytes.length);
    out.setRange(0, _nonceLength, nonce);
    for (var i = 0; i < plainBytes.length; i++) {
      out[_nonceLength + i] = plainBytes[i] ^ keystream[i];
    }
    return '$prefix${base64Url.encode(out).replaceAll('=', '')}';
  }

  /// Decodes an `obf1:` token bound to [salt], or returns plaintext as-is.
  static String decode(String value, {required String salt}) {
    if (!isObfuscated(value)) return value;
    final payload = value.substring(prefix.length);
    final normalized = base64Url.normalize(payload);
    final Uint8List raw;
    try {
      raw = base64Url.decode(normalized);
    } on FormatException catch (e) {
      throw StateError('Invalid obfuscated config value for "$salt": $e');
    }
    if (raw.length < _nonceLength) {
      throw StateError('Truncated obfuscated config value for "$salt".');
    }
    final nonce = Uint8List.sublistView(raw, 0, _nonceLength);
    final cipherLen = raw.length - _nonceLength;
    final keystream = _deriveKeystream(
      length: cipherLen,
      nonce: nonce,
      salt: salt,
    );
    final plainBytes = Uint8List(cipherLen);
    for (var i = 0; i < cipherLen; i++) {
      plainBytes[i] = raw[_nonceLength + i] ^ keystream[i];
    }
    try {
      return utf8.decode(plainBytes);
    } on FormatException catch (e) {
      throw StateError('Unable to decode config value for "$salt": $e');
    }
  }

  /// Returns a copy of [env] with every non-empty key in [sensitiveKeys]
  /// encoded via [encode].
  static Map<String, dynamic> obfuscateEnvMap(
    Map<String, dynamic> env, {
    Random? random,
  }) {
    final result = <String, dynamic>{};
    for (final entry in env.entries) {
      final value = entry.value;
      if (sensitiveKeys.contains(entry.key) &&
          value is String &&
          value.trim().isNotEmpty) {
        result[entry.key] = encode(
          value.trim(),
          salt: entry.key,
          random: random,
        );
      } else {
        result[entry.key] = value;
      }
    }
    return result;
  }

  /// Deterministic byte stream derived from [_pepper], [salt], and [nonce].
  static Uint8List _deriveKeystream({
    required int length,
    required Uint8List nonce,
    required String salt,
  }) {
    final saltBytes = utf8.encode(salt);
    var state = 0x811c9dc5;
    void mix(int byte) {
      state ^= byte & 0xff;
      state = (state * 0x01000193) & 0xffffffff;
    }

    for (final b in _pepper) {
      mix(b);
    }
    for (final b in saltBytes) {
      mix(b);
    }
    for (final b in nonce) {
      mix(b);
    }

    final stream = Uint8List(length);
    for (var i = 0; i < length; i++) {
      // Advance xorshift32 + Weyl-style constant for uniform byte distribution.
      state ^= (state << 13) & 0xffffffff;
      state ^= (state >> 17) & 0xffffffff;
      state ^= (state << 5) & 0xffffffff;
      state = (state + 0x9e3779b9 + i) & 0xffffffff;
      final mask = _pepper[i % _pepper.length] ^ nonce[i % nonce.length];
      stream[i] = ((state >> 16) ^ (state & 0xff) ^ mask) & 0xff;
    }
    return stream;
  }
}
