import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/core/utils/helpers/background_parser.dart';
import 'package:oms_shared/app/data/api/http_response.dart';
import 'package:oms_shared/app/data/models/market_identifier.dart';
import 'package:oms_shared/app/data/providers/home_provider.dart';
import 'package:oms_shared/app/data/repositories/api_market_chart_repository.dart';

import '../../../helpers/test_env.dart';

int _sumList(List<int> items) => items.fold(0, (a, b) => a + b);

class _StubHomeProvider extends HomeProvider {
  _StubHomeProvider({this.historicalResponse, this.indexChart2Response});

  final Response? historicalResponse;
  final Response? indexChart2Response;

  @override
  Future<Response> getHistoricalVolume(
    String path,
    String tickerName,
    MarketIdentifier orderBook,
  ) async =>
      historicalResponse ?? const Response(statusCode: 404, body: null);

  @override
  Future<Response> fetchIndexChartData({
    required String fsym,
    required int resolution,
    required int fromTs,
    required int toTs,
  }) async =>
      indexChart2Response ?? const Response(statusCode: 404, body: null);
}

void main() {
  setUpAll(initTestAppConfig);

  group('runBackgroundParse', () {
    test('runs inline when shouldOffload is false', () async {
      final result = await runBackgroundParse(
        _sumList,
        const [1, 2, 3, 4],
        shouldOffload: false,
      );
      expect(result, 10);
    });

    test('runs in a background Isolate when shouldOffload is true', () async {
      final result = await runBackgroundParse(
        _sumList,
        List<int>.generate(1000, (i) => i + 1),
        shouldOffload: true,
      );
      expect(result, 500500);
    });
  });

  group('ApiMarketChartRepository background parsing', () {
    test(
      'offloads multi-week historical volume payload to background isolate and sorts newest first',
      () async {
        // 6 weeks x 5 days = 30 daily entries (exceeds >= 4 weeks offload threshold).
        final weeks = List<Map<String, dynamic>>.generate(6, (w) {
          final days = List<Map<String, dynamic>>.generate(5, (d) {
            final dayNum = (w * 5 + d + 1).toString().padLeft(2, '0');
            return <String, dynamic>{
              'date': '2026-11-$dayNum',
              'open': 100.0 + d,
              'high': 110.0 + d,
              'low': 95.0 + d,
              'close': 105.0 + w + d,
              'volume': 1000 * (w + 1),
            };
          });
          return <String, dynamic>{'week': w + 1, 'daily_details': days};
        });

        final provider = _StubHomeProvider(
          historicalResponse: Response(
            statusCode: 200,
            body: <String, dynamic>{
              'success': true,
              'orderbook': 101,
              'ticker_name': 'GP',
              'data': weeks,
            },
          ),
        );

        final repo = ApiMarketChartRepository(homeProvider: provider);
        final res = await repo.getHistoricalVolume('GP', 101);

        expect(res?.data, isNotNull);
        expect(res?.data?.tickerName, 'GP');
        expect(res?.data?.orderbook, 101);
        expect(res?.data?.data.length, 30);
        // Sorted newest first by PriceTableResponse.fromJson.
        expect(res?.data?.data.first.date, '2026-11-30');
        expect(res?.data?.data.last.date, '2026-11-01');
      },
    );

    test(
      'offloads large index chart payload (60 points) to background isolate',
      () async {
        final points = List<Map<String, dynamic>>.generate(
          60,
          (i) => <String, dynamic>{
            'time': 1700000000 + i * 60,
            'open': 6200.0 + i,
            'high': 6210.0 + i,
            'low': 6190.0 + i,
            'close': 6205.0 + i,
            'volume': 50000 + i,
          },
        );
        final provider = _StubHomeProvider(
          indexChart2Response: Response(statusCode: 200, body: points),
        );

        final repo = ApiMarketChartRepository(homeProvider: provider);
        final res = await repo.fetchIndexChartData(
          fsym: 'DSEX',
          resolution: 5,
          fromTs: 1700000000,
          toTs: 1700003600,
        );

        expect(res.data, isNotNull);
        expect(res.data?.length, 60);
      },
    );
  });
}
