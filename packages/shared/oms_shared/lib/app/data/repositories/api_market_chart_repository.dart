import '../../core/utils/helpers/background_parser.dart';
import '../../core/utils/helpers/log_helper.dart';
import '../../core/values/api_url.dart';
import '../api/api_response.dart';
import '../models/market_identifier.dart';
import '../models/response/historical_volume.dart' show PriceTableResponse;
import '../models/response/index_chart_model.dart'
    show IndexChartModel, indexChartModelFromJson;
import '../models/response/index_chart_model2.dart'
    show IndexChartModel2, indexChartModel2FromJson;
import '../providers/home_provider.dart';
import 'market_chart_repository.dart' show MarketChartRepository;

/// Threshold above which JSON list/map parsing is offloaded to a background
/// isolate to avoid janking the UI thread while keeping tiny payloads inline.
const int _isolateOffloadItemThreshold = 40;
const int _isolateOffloadCharThreshold = 16 * 1024;

PriceTableResponse _parsePriceTable(Map<String, dynamic> body) =>
    PriceTableResponse.fromJson(body);

List<IndexChartModel> _parseIndexChart(dynamic body) =>
    indexChartModelFromJson(body);

List<IndexChartModel2> _parseIndexChart2(dynamic body) =>
    indexChartModel2FromJson(body);

bool _shouldOffloadBody(dynamic body) {
  if (body is String) return body.length >= _isolateOffloadCharThreshold;
  if (body is List) return body.length >= _isolateOffloadItemThreshold;
  if (body is Map) {
    final data = body['data'];
    if (data is List) return data.length >= 4; // nested weekly daily_details
    return body.length >= _isolateOffloadItemThreshold;
  }
  return false;
}

/// API-backed adapter for market chart and historical data.
class ApiMarketChartRepository implements MarketChartRepository {
  ApiMarketChartRepository({required this.homeProvider});

  final HomeProvider homeProvider;

  @override
  Future<ApiResponse<PriceTableResponse>?> getHistoricalVolume(
    String tickerName,
    MarketIdentifier orderBook,
  ) async {
    final response = await homeProvider.getHistoricalVolume(
      ApiUrl.getHistoricalVolumeData,
      tickerName,
      orderBook,
    );
    debugLog(
      () =>
          'getHistoricalVolume $tickerName $orderBook response: ${ApiUrl.getHistoricalVolumeData}',
    );
    try {
      if (response.statusCode == 200 && response.body is Map<String, dynamic>) {
        final body = response.body as Map<String, dynamic>;
        final result = await runBackgroundParse(
          _parsePriceTable,
          body,
          shouldOffload: _shouldOffloadBody(body),
        );
        debugLog(
          () => 'getHistoricalVolume success: ${result.tickerName} (${result.data.length} days)',
        );
        return ApiResponse.success(result);
      }
      return ApiResponse.error('');
    } on Exception catch (error) {
      debugLog(() => 'getHistoricalVolume error:: $error');
      return ApiResponse.error('error');
    }
  }

  @override
  Future<ApiResponse<List<IndexChartModel>>> getIndexChart(
    String name,
    String fromDate,
    String toDate,
  ) async {
    final response = await homeProvider.getIndexChart(
      ApiUrl.getIndexChart(name, fromDate, toDate),
    );
    try {
      if (response.statusCode == 200) {
        final result = await runBackgroundParse(
          _parseIndexChart,
          response.body,
          shouldOffload: _shouldOffloadBody(response.body),
        );
        debugLog(() => 'getIndexChart success: ${result.length} points');
        return ApiResponse.success(result);
      }
      return ApiResponse.error('');
    } on Exception catch (error) {
      debugLog(() => 'getIndexChart error:: $error');
      return ApiResponse.error('error');
    }
  }

  @override
  Future<ApiResponse<List<IndexChartModel2>>> fetchIndexChartData({
    required String fsym,
    required int resolution,
    required int fromTs,
    required int toTs,
  }) async {
    final response = await homeProvider.fetchIndexChartData(
      fsym: fsym,
      resolution: resolution,
      fromTs: fromTs,
      toTs: toTs,
    );
    debugLog(
      () =>
          'fetchIndexChartData $fsym ($fromTs..$toTs) len=${response.body is List ? (response.body as List).length : 0}',
    );
    try {
      if (response.statusCode == 200) {
        final result = await runBackgroundParse(
          _parseIndexChart2,
          response.body,
          shouldOffload: _shouldOffloadBody(response.body),
        );
        debugLog(() => 'fetchIndexChartData success: ${result.length} points');
        return ApiResponse.success(result);
      }
      return ApiResponse.error('');
    } on Exception catch (error) {
      debugLog(() => 'fetchIndexChartData error:: $error');
      return ApiResponse.error('error');
    }
  }
}
