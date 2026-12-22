import 'package:broker_config/broker_config.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/data/api/tls_pinning.dart';

import '../../helpers/test_env.dart';

void main() {
  tearDown(() {
    TlsPinning.modeOverride = null;
    TlsPinning.envPinningModeOverride = null;
    TlsPinning.envPinnedCasOverride = null;
    initTestAppConfig();
  });

  test('pinning off (default): a Dio client keeps its own adapter', () {
    initTestAppConfig();
    final client = Dio();
    final adapter = client.httpClientAdapter;

    expect(TlsPinning.isEnforced, isFalse);
    expect(identical(TlsPinning.pin(client), client), isTrue);
    expect(identical(client.httpClientAdapter, adapter), isTrue);
  });

  test('OMS_TLS_PINNING=enforce: Dio uses the pinned HttpClient', () {
    initTestAppConfig(extra: {'OMS_TLS_PINNING': 'enforce'});
    final client = TlsPinning.pin(Dio());

    expect(TlsPinning.isEnforced, isTrue);
    final adapter = client.httpClientAdapter;
    expect(adapter, isA<IOHttpClientAdapter>());
    expect((adapter as IOHttpClientAdapter).createHttpClient, isNotNull);
  });

  test('the pinned HttpClient builds from the house CA list', () {
    initTestAppConfig(
      extra: {'OMS_TLS_PINNING': 'enforce', 'OMS_TLS_PINNED_CAS': 'gts'},
    );
    final first = TlsPinning.createPinnedHttpClient();
    final second = TlsPinning.createPinnedHttpClient();
    expect(first, isNot(same(second)));
    first.close(force: true);
    second.close(force: true);
  });

  test('modeOverride takes precedence for pinning enforcement', () {
    initTestAppConfig();
    expect(TlsPinning.isEnforced, isFalse);
    TlsPinning.modeOverride = TlsPinningMode.enforce;
    expect(TlsPinning.isEnforced, isTrue);
  });
}
