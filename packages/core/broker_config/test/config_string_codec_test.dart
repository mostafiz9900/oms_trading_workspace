import 'dart:math';

import 'package:broker_config/broker_config.dart';
import 'package:test/test.dart';

void main() {
  group('ConfigStringCodec', () {
    test('encodes and decodes URLs without exposing plaintext scheme or host', () {
      const url = 'https://api-admin.fistradebd.com/';
      final encoded = ConfigStringCodec.encode(
        url,
        salt: 'OMS_API_BASE_URL',
        random: Random(42),
      );

      expect(ConfigStringCodec.isObfuscated(encoded), isTrue);
      expect(encoded.contains('https://'), isFalse);
      expect(encoded.contains('fistradebd'), isFalse);
      expect(
        ConfigStringCodec.decode(encoded, salt: 'OMS_API_BASE_URL'),
        equals(url),
      );
    });

    test('uses a random nonce so repeated encodes produce distinct tokens', () {
      const url = 'wss://itchservice.skytrade.us/market';
      final a = ConfigStringCodec.encode(url, salt: 'OMS_SOCKET_MARKET_URL');
      final b = ConfigStringCodec.encode(url, salt: 'OMS_SOCKET_MARKET_URL');

      expect(a, isNot(equals(b)));
      expect(
        ConfigStringCodec.decode(a, salt: 'OMS_SOCKET_MARKET_URL'),
        equals(url),
      );
      expect(
        ConfigStringCodec.decode(b, salt: 'OMS_SOCKET_MARKET_URL'),
        equals(url),
      );
    });

    test('passes plaintext values through decode unchanged', () {
      const plain = 'https://api-admin.skytrade.us/';
      expect(ConfigStringCodec.isObfuscated(plain), isFalse);
      expect(
        ConfigStringCodec.decode(plain, salt: 'OMS_API_BASE_URL'),
        equals(plain),
      );
    });

    test('obfuscateEnvMap encodes only sensitive endpoint keys', () {
      final env = <String, dynamic>{
        'OMS_HOUSE_ID': 'fakhrul',
        'OMS_HOUSE_NAME': 'Fakhrul Securities',
        'OMS_ENV': 'prod',
        'OMS_API_BASE_URL': 'https://api-admin.fistradebd.com/',
        'OMS_SOCKET_MARKET_URL': 'wss://itchservice.fistradebd.com/market',
        'OMS_CSE_SOCKET_MARKET_URL': 'wss://cse.example.com/market',
        'OMS_TLS_PINNING': 'enforce',
        'OMS_TLS_PINNED_CAS': 'isrg,gts',
      };

      final obf = ConfigStringCodec.obfuscateEnvMap(env, random: Random(7));

      expect(obf['OMS_HOUSE_ID'], 'fakhrul');
      expect(obf['OMS_TLS_PINNING'], 'enforce');
      expect(obf['OMS_TLS_PINNED_CAS'], 'isrg,gts');
      expect(
        ConfigStringCodec.isObfuscated(obf['OMS_API_BASE_URL'] as String),
        isTrue,
      );
      expect(
        ConfigStringCodec.isObfuscated(obf['OMS_SOCKET_MARKET_URL'] as String),
        isTrue,
      );
      expect(
        ConfigStringCodec.isObfuscated(
          obf['OMS_CSE_SOCKET_MARKET_URL'] as String,
        ),
        isTrue,
      );

      // Every obfuscated value decodes back to the original endpoint.
      for (final key in [
        'OMS_API_BASE_URL',
        'OMS_SOCKET_MARKET_URL',
        'OMS_CSE_SOCKET_MARKET_URL',
      ]) {
        expect(
          ConfigStringCodec.decode(obf[key] as String, salt: key),
          equals(env[key]),
        );
      }
    });

    test('BrokerHouseConfig.load decodes obfuscated endpoint values', () {
      final raw = <String, String>{
        'OMS_HOUSE_ID': 'fakhrul',
        'OMS_HOUSE_NAME': 'Fakhrul Securities',
        'BASE_URL': ConfigStringCodec.encode(
          'https://api-admin.fistradebd.com/',
          salt: 'OMS_API_BASE_URL',
          random: Random(1),
        ),
        'BASE_URL_CHART': ConfigStringCodec.encode(
          'https://itch-chart.skytrade.us/',
          salt: 'OMS_API_CHART_BASE_URL',
          random: Random(2),
        ),
        'BASE_URL_ITCH': ConfigStringCodec.encode(
          'https://itchservice.skytrade.us/',
          salt: 'OMS_API_ITCH_BASE_URL',
          random: Random(3),
        ),
        'SOCKET_BASE_URL': ConfigStringCodec.encode(
          'wss://api-admin.fistradebd.com/',
          salt: 'OMS_SOCKET_BASE_URL',
          random: Random(4),
        ),
        'market_url': ConfigStringCodec.encode(
          'wss://itchservice.fistradebd.com/market',
          salt: 'OMS_SOCKET_MARKET_URL',
          random: Random(5),
        ),
        'NEWS_URL': ConfigStringCodec.encode(
          'wss://itch.fistradebd.com/socket-api/v1/news/ws',
          salt: 'OMS_SOCKET_NEWS_URL',
          random: Random(6),
        ),
        'INDEX_URL': ConfigStringCodec.encode(
          'wss://itchservice.fistradebd.com/index',
          salt: 'OMS_SOCKET_INDEX_URL',
          random: Random(7),
        ),
        'MARKET_DEPTH': ConfigStringCodec.encode(
          'wss://itchservice.fistradebd.com/marketdepth',
          salt: 'OMS_SOCKET_MARKET_DEPTH_URL',
          random: Random(8),
        ),
        'NEWS_URL_TIME_SALES': ConfigStringCodec.encode(
          'wss://itchservice.fistradebd.com/events',
          salt: 'OMS_SOCKET_NEWS_TIME_SALES_URL',
          random: Random(9),
        ),
        'OMS_TLS_PINNING': 'enforce',
        'OMS_TLS_PINNED_CAS': 'isrg,gts',
      };

      final config = BrokerHouseConfig.load(
        environment: 'prod',
        fallbackValues: raw,
      );

      expect(config.apiBaseUrl, 'https://api-admin.fistradebd.com/');
      expect(config.marketSocketUrl, 'wss://itchservice.fistradebd.com/market');
      expect(config.tlsPinning, TlsPinningMode.enforce);
      expect(config.tlsPinnedCas, ['isrg', 'gts']);
    });
  });
}
