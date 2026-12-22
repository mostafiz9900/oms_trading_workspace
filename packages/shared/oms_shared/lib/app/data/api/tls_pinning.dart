import 'dart:io';

import 'package:broker_config/broker_config.dart';
import 'package:dio/dio.dart' as dio;
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/values/app_config.dart';

/// Applies the house's TLS pinning (`OMS_TLS_PINNING` / `OMS_TLS_PINNED_CAS`)
/// to every Dio client and WebSocket.
///
/// When pinning is off (the default) nothing changes: Dio keeps its own
/// adapter and sockets open through [WebSocketChannel.connect], exactly as
/// before. When it is enforced, only the house's pinned root CAs are trusted.
/// Flutter's networking ignores Android `network_security_config` pin-sets and
/// iOS `NSPinnedDomains`, so pinning has to happen here.
abstract final class TlsPinning {
  static SecurityContext? _context;
  static List<String>? _contextCas;

  /// Test-only override of the house's pinning mode.
  @visibleForTesting
  static TlsPinningMode? modeOverride;

  /// Test-only overrides for compile-time fallback values used when
  /// [AppConfig] has not been initialized (e.g., background isolates).
  @visibleForTesting
  static String? envPinningModeOverride;
  @visibleForTesting
  static String? envPinnedCasOverride;

  static const String _envPinningMode = String.fromEnvironment(
    'OMS_TLS_PINNING',
  );
  static const String _envPinnedCas = String.fromEnvironment(
    'OMS_TLS_PINNED_CAS',
  );

  static BrokerHouseConfig? get _house {
    try {
      return AppConfig.house;
    } on StateError {
      return null; // AppConfig not bound (e.g. a background isolate)
    }
  }

  static TlsPinningMode get _effectiveMode {
    if (modeOverride != null) return modeOverride!;
    final houseMode = _house?.tlsPinning;
    if (houseMode != null) return houseMode;
    final raw = envPinningModeOverride ?? _envPinningMode;
    try {
      return TlsPinningMode.parse(raw);
    } on StateError {
      return TlsPinningMode.enforce;
    }
  }

  static bool get isEnforced => _effectiveMode == TlsPinningMode.enforce;

  static List<String> get _cas {
    final houseCas = _house?.tlsPinnedCas;
    if (houseCas != null) return houseCas;
    final raw = envPinnedCasOverride ?? _envPinnedCas;
    try {
      return PinnedCertificateAuthorities.parseIds(raw);
    } on StateError {
      return PinnedCertificateAuthorities.defaultIds;
    }
  }

  /// An [HttpClient] that trusts only the pinned root CAs.
  static HttpClient createPinnedHttpClient() {
    final cas = _cas;
    if (_context == null || !listEquals(_contextCas, cas)) {
      _context = PinnedCertificateAuthorities.securityContext(cas);
      _contextCas = cas;
    }
    return HttpClient(context: _context);
  }

  /// Returns [client], pinned when the house enforces pinning.
  static dio.Dio pin(dio.Dio client) {
    if (isEnforced) {
      client.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: createPinnedHttpClient,
      );
    }
    return client;
  }

  /// Opens a WebSocket, pinned when the house enforces pinning.
  static WebSocketChannel connect(Uri uri) => isEnforced
      ? IOWebSocketChannel.connect(uri, customClient: createPinnedHttpClient())
      : WebSocketChannel.connect(uri);
}
