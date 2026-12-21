import 'package:dio/dio.dart';

import '../../../core/utils/helpers/log_helper.dart';
import '../../../core/values/app_config.dart';
import '../../../data/api/tls_pinning.dart';

import 'package:getxify/getxify.dart';

import '../../../data/models/response/companies_model.dart';
import '../../../data/models/response/dividend_model.dart';
import '../../../data/models/response/eps_model.dart';

class CompaniesController extends GetxController {
  final Dio _httpClient = TlsPinning.pin(Dio());

  @override
  void onClose() {
    _httpClient.close(force: true);
    _connect.close(force: true);
    super.onClose();
  }

  final _connect = TlsPinning.pin(
    Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        responseType: ResponseType.json,
        validateStatus: (status) => status != null,
      ),
    ),
  );

  CompaniesModel? companies;
  bool isLoading = false;
  String error = '';
  int _companyRequestSeq = 0;

  Future<CompaniesModel?> getCompanies(String symbol) async {
    final cleanSymbol = symbol.trim();
    if (cleanSymbol.isEmpty || cleanSymbol.toLowerCase() == 'null') {
      return null;
    }

    final requestSeq = ++_companyRequestSeq;
    try {
      isLoading = true;
      error = '';
      update(); // notify GetBuilder: show loader

      final url =
          '${AppConfig.baseURLItch}api/company/fundamentals?code=${Uri.encodeQueryComponent(cleanSymbol)}';
      printLog('url:::get companies:$url');

      final response = await _connect.get(url);

      if (response.statusCode == 200 && response.data != null) {
        CompaniesModel? parsed;
        if (response.data is String) {
          final body = (response.data as String).trim();
          if (body.isNotEmpty) {
            parsed = companiesModelFromJson(body);
          }
        } else if (response.data is Map) {
          parsed = CompaniesModel.fromJson(
            Map<String, dynamic>.from(response.data as Map),
          );
        }
        if (parsed != null) {
          if (requestSeq == _companyRequestSeq) {
            companies = parsed;
          }
          return parsed;
        }
        if (requestSeq == _companyRequestSeq) {
          error = 'Empty or unexpected company payload';
        }
      } else {
        if (requestSeq == _companyRequestSeq) {
          error =
              'Error: ${response.statusCode} ${response.statusMessage ?? ''}';
        }
      }
    } catch (e, stackTrace) {
      if (requestSeq == _companyRequestSeq) {
        error = 'getCompanies parsing/request error: $e';
      }
      printLog('getCompanies parsing/request error: $e\n$stackTrace');
    } finally {
      if (requestSeq == _companyRequestSeq) {
        isLoading = false;
        if (error.isNotEmpty) {
          printLog('getCompanies error::: $error');
        }
        if (!isClosed) update();
      }
    }
    return null;
  }

  Future<DividendModel?> getDividend(String symbol) async {
    try {
      isLoading = true;
      error = '';
      update(); // notify GetBuilder: show loader
      var url = '${AppConfig.baseURLChart}dividends/symbol/$symbol';
      printLog('url:::get dividends:$url');
      final response = await _connect.get(url);
      printLog('response:: dividends:: ${response.statusCode}');
      printLog('response:: dividends:: ${response.data}');
      if (response.statusCode == 200) {
        // Response data may be a Map or a JSON String depending on server headers.
        if (response.data is String) {
          var dividend = dividendModelFromMap(response.data as String);
          return dividend;
        } else if (response.data is Map<String, dynamic>) {
          var dividend = DividendModel.fromMap(
            Map<String, dynamic>.from(response.data),
          );
          return dividend;
        } else {
          var dividend = DividendModel.fromMap(response.data ?? '');
          return dividend;
        }
      } else {
        error = 'Error: ${response.statusCode} ${response.statusMessage ?? ''}';
      }
    } on Exception catch (e) {
      error = 'Exception: $e';
    } finally {
      isLoading = false;
      if (error.isNotEmpty) {
        printLog('getDividend error::: $error');
      }
      if (!isClosed) update(); // notify GetBuilder to refresh UI with new state
    }
    return null;
  }

  Future<EpsModel?> fetchQuarterEPS({
    required String symbol,
    required String quarter,
    required int year,
  }) async {
    final url =
        "${AppConfig.baseURLChart}financial-reports_spetials/$symbol/$year/eps?quarter=$quarter&use_cumulative=false&search_previous_years=true";

    final response = await _httpClient.get(url);

    if (response.statusCode == 200 && response.data != null) {
      return EpsModel.fromMap(Map<String, dynamic>.from(response.data));
    }
    return null;
  }

  Future<Map<String, EpsModel>> getYearlyEPS(String symbol, int year) async {
    Map<String, EpsModel> epsMap = {};

    List<String> quarters = ["Q1", "Q2", "Q3", "Q4"];

    for (var q in quarters) {
      final data = await fetchQuarterEPS(
        symbol: symbol,
        quarter: q,
        year: year,
      );
      if (data != null) {
        epsMap[q] = data;
      }
    }

    return epsMap;
  }
}

// 1. HTTP Client Provider

// 2. State Class

// 4. Provider

// 3. Notifier Class

// 4. Provider
