import 'dart:io';

import 'package:broker_config/broker_config.dart';
import 'package:test/test.dart';

Map<String, String> _env([Map<String, String> extra = const {}]) => {
  'OMS_HOUSE_ID': 'demo',
  'OMS_HOUSE_NAME': 'Demo',
  'BASE_URL': 'https://api.example.com/',
  'BASE_URL_CHART': 'https://chart.example.com/',
  'BASE_URL_ITCH': 'https://itch.example.com/',
  'SOCKET_BASE_URL': 'wss://socket.example.com/',
  'market_url': 'wss://socket.example.com/market',
  'NEWS_URL': 'wss://socket.example.com/news',
  'INDEX_URL': 'wss://socket.example.com/index',
  'MARKET_DEPTH': 'wss://socket.example.com/depth',
  'NEWS_URL_TIME_SALES': 'wss://socket.example.com/news-time-sales',
  'OMS_BRAND_APP_ICON_ASSET': 'a.png',
  'OMS_BRAND_LOGO_ASSET': 'a.svg',
  'OMS_BRAND_DARK_LOGO_ASSET': 'a.svg',
  'OMS_BRAND_SPLASH_ASSET': 'a.svg',
  'OMS_BRAND_DARK_SPLASH_ASSET': 'a.svg',
  'OMS_BRAND_ONBOARDING_FIRST_ASSET': 'a.png',
  'OMS_BRAND_ONBOARDING_SECOND_ASSET': 'a.png',
  'OMS_DEFAULT_LOCALE': 'en_US',
  'OMS_BRAND_PRIMARY_COLOR': '#184A94',
  'OMS_BRAND_ACCENT_COLOR': '#177DFF',
  'OMS_BRAND_BUTTON_COLOR': '#177DFF',
  ...extra,
};

BrokerHouseConfig _load([Map<String, String> extra = const {}]) =>
    BrokerHouseConfig.load(environment: 'uat', fallbackValues: _env(extra));

void main() {
  group('TLS pinning config', () {
    test('is off with the default CAs when the env has no pinning keys', () {
      final config = _load();
      expect(config.tlsPinning, TlsPinningMode.off);
      expect(config.tlsPinnedCas, ['isrg', 'gts']);
    });

    test('reads enforce and the CA list', () {
      final config = _load({
        'OMS_TLS_PINNING': 'enforce',
        'OMS_TLS_PINNED_CAS': 'gts, isrg',
      });
      expect(config.tlsPinning, TlsPinningMode.enforce);
      expect(config.tlsPinnedCas, ['gts', 'isrg']);
    });

    test('rejects an unknown mode or CA id', () {
      expect(() => _load({'OMS_TLS_PINNING': 'on'}), throwsStateError);
      expect(
        () => _load({'OMS_TLS_PINNED_CAS': 'isrg,acme'}),
        throwsStateError,
      );
    });

    test('every pinned root is a valid certificate', () {
      for (final id in PinnedCertificateAuthorities.pems.keys) {
        expect(
          () => PinnedCertificateAuthorities.securityContext([id]),
          returnsNormally,
          reason: id,
        );
      }
      expect(
        PinnedCertificateAuthorities.securityContext(
          PinnedCertificateAuthorities.defaultIds,
        ),
        isA<SecurityContext>(),
      );
    });
  });

  group('Transport security', () {
    test('API and socket URLs must use https / wss', () {
      expect(
        () => _load({'BASE_URL': 'http://api.example.com/'}),
        throwsStateError,
      );
      expect(
        () => _load({'BASE_URL_CHART': 'http://chart.example.com/'}),
        throwsStateError,
      );
      expect(
        () => _load({'market_url': 'ws://socket.example.com/market'}),
        throwsStateError,
      );
      expect(
        () => _load({'OMS_CSE_SOCKET_MARKET_URL': 'ws://cse.example.com/m'}),
        throwsStateError,
      );
    });

    test('the contract page may still be http (opened in the browser)', () {
      expect(
        _load({'OMS_CONTRACT_URL': 'http://www.example.com/c'}).contractUrl,
        'http://www.example.com/c',
      );
    });
  });

  group('Tenant isolation', () {
    test('a missing OMS_HOUSE_ID fails instead of becoming another house', () {
      final env = _env()..remove('OMS_HOUSE_ID');
      expect(
        () => BrokerHouseConfig.load(environment: 'uat', fallbackValues: env),
        throwsStateError,
      );
    });
  });
}
