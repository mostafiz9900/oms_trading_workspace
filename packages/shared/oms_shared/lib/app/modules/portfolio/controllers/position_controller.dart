import 'dart:async';
import 'dart:convert';

import 'package:oms_shared/app/core/utils/helpers/log_helper.dart';

import '../../../core/utils/extensions/market_model_extensions.dart';
import '../../../core/values/app_config.dart';
import '../../../core/values/storage.dart';
import '../../../data/models/response/market_model.dart';
import '../../../data/models/response/user_profile.dart';
import '../../../data/services/socket_db_service.dart';
import '../../../data/services/storage_service.dart';
import '../../home/controllers/home_controller.dart';

import 'package:oms_shared/app/data/models/response/position_response.dart';
import 'package:getxify/getxify.dart';

/// Sort options for the Portfolio → Position holdings list.
enum PositionSortMode {
  defaultOrder,
  pnlPctDesc,
  dayPctDesc,
  valueDesc,
  symbolAsc,
}

/// Aggregated sector weight for the Portfolio → Position sector allocation bar.
typedef SectorAllocationSlice = ({
  String sector,
  double marketValue,
  double weightPercent,
  int count,
});

class PositionController extends GetxController {
  /// Scoped GetBuilder ID notified only when holdings / saleable quantities
  /// or snapshot loading state change (never on 500ms market price ticks).
  static const String saleableUpdateId = 'position_saleable';

  HomeController _homeCont = Get.find<HomeController>();

  /// Follows the live HomeController: logout deletes it and login puts a new
  /// one, while this controller can outlive it.
  HomeController get homeCont => _homeCont = HomeController.live ?? _homeCont;
  final webSocketService = Get.find<WebSocketService>();
  final RxInt selectedViewMode = 1.obs;
  var positions = PositionResponse();
  var isLoading = false;
  var isInitialized = false;
  bool _isInitializing = false;
  int _sessionGeneration = 0;
  String? _connectedInvestorCode;
  final String socketId = 'position_socket';

  String searchQuery = '';
  bool sortByProfit = false;
  PositionSortMode sortMode = PositionSortMode.defaultOrder;

  List<PositionModel>? _indexedPositionsRef;
  Map<String, int> _saleableByIsin = const {};
  Map<String, int> _saleableByCode = const {};
  Map<String, PositionModel> _positionByIsin = const {};
  Map<String, PositionModel> _positionByCode = const {};

  /// True while waiting for the first position snapshot from the socket.
  bool get isPositionSnapshotPending => isLoading && positions.data == null;

  static String _normalizeIsin(String? value) =>
      (value ?? '').trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static String _normalizeCode(String? value) =>
      (value ?? '').trim().toUpperCase();

  void _ensurePositionIndexes() {
    final data = positions.data;
    if (identical(_indexedPositionsRef, data)) return;
    _indexedPositionsRef = data;
    if (data == null || data.isEmpty) {
      _saleableByIsin = const {};
      _saleableByCode = const {};
      _positionByIsin = const {};
      _positionByCode = const {};
      return;
    }
    final byIsin = <String, int>{};
    final byCode = <String, int>{};
    final posByIsin = <String, PositionModel>{};
    final posByCode = <String, PositionModel>{};
    for (final item in data) {
      final qty = item.sellablePosition ?? 0;
      final isin = _normalizeIsin(item.isin);
      if (isin.isNotEmpty) {
        byIsin[isin] = (byIsin[isin] ?? 0) + qty;
        posByIsin.putIfAbsent(isin, () => item);
      }
      final code = _normalizeCode(item.securityCode);
      if (code.isNotEmpty) {
        byCode[code] = (byCode[code] ?? 0) + qty;
        posByCode.putIfAbsent(code, () => item);
      }
    }
    _saleableByIsin = byIsin;
    _saleableByCode = byCode;
    _positionByIsin = posByIsin;
    _positionByCode = posByCode;
  }

  /// O(1) holding [PositionModel] for [market] (avgPrice, totalQty,
  /// sellablePosition, realizedPnl), matched by normalized ISIN then symbol.
  PositionModel? positionFor(MarketModel market) {
    _ensurePositionIndexes();
    final isin = _normalizeIsin(market.isinCode);
    if (isin.isNotEmpty) {
      final matched = _positionByIsin[isin];
      if (matched != null) return matched;
    }
    for (final raw in [market.shortName, market.filterName, market.ticker]) {
      final code = _normalizeCode(raw);
      if (code.isNotEmpty) {
        final matched = _positionByCode[code];
        if (matched != null) return matched;
      }
    }
    return null;
  }

  /// O(1) saleable quantity (`sellable_position`) for [market].
  ///
  /// Matches by normalized ISIN first (shared across DSE & CSE for the same
  /// instrument), then falls back to `shortName`, `filterName`, or `ticker`.
  int saleableQtyFor(MarketModel market) {
    _ensurePositionIndexes();
    final isin = _normalizeIsin(market.isinCode);
    if (isin.isNotEmpty) {
      final matched = _saleableByIsin[isin];
      if (matched != null) return matched;
    }
    for (final raw in [market.shortName, market.filterName, market.ticker]) {
      final code = _normalizeCode(raw);
      if (code.isNotEmpty) {
        final matched = _saleableByCode[code];
        if (matched != null) return matched;
      }
    }
    return 0;
  }

  void _notifyPositionsChanged() {
    update();
    update([saleableUpdateId]);
  }

  Timer? _initTimer;

  @override
  void onInit() {
    super.onInit();
    _initTimer = Timer(Duration.zero, () {
      if (!isClosed && !isInitialized) {
        initializePosition();
      }
    });
  }

  void updateSearchQuery(String query) {
    final normalized = query.trim().toLowerCase();
    if (searchQuery == normalized) return;
    searchQuery = normalized;
    update();
  }

  void setSortMode(PositionSortMode mode) {
    if (sortMode == mode) return;
    sortMode = mode;
    sortByProfit = mode == PositionSortMode.pnlPctDesc;
    update();
  }

  void toggleSort() {
    sortByProfit = !sortByProfit;
    sortMode = sortByProfit
        ? PositionSortMode.pnlPctDesc
        : PositionSortMode.defaultOrder;
    update();
  }

  List<PositionModel> get filteredPositions {
    final raw = positions.data;
    if (raw == null || raw.isEmpty) return const [];

    final query = searchQuery.trim().toLowerCase();
    final List<PositionModel> list = query.isEmpty
        ? List<PositionModel>.from(raw)
        : raw.where((item) {
            if ((item.securityCode ?? '').toLowerCase().contains(query)) {
              return true;
            }
            final market = getMarketData(item.isin);
            if ((market.fullName ?? '').toLowerCase().contains(query)) {
              return true;
            }
            if ((market.sector ?? '').toLowerCase().contains(query)) {
              return true;
            }
            return false;
          }).toList();

    final effectiveSort =
        sortMode == PositionSortMode.defaultOrder && sortByProfit
            ? PositionSortMode.pnlPctDesc
            : sortMode;

    switch (effectiveSort) {
      case PositionSortMode.defaultOrder:
        break;
      case PositionSortMode.pnlPctDesc:
        list.sort((a, b) {
          final marketA = getMarketData(a.isin);
          final marketB = getMarketData(b.isin);
          final pnlA = calculationMarketValuePercentage(
            last: marketA.activePrice,
            reference: a.avgPrice,
          );
          final pnlB = calculationMarketValuePercentage(
            last: marketB.activePrice,
            reference: b.avgPrice,
          );
          return pnlB.compareTo(pnlA);
        });
      case PositionSortMode.dayPctDesc:
        list.sort((a, b) {
          final dayA = getMarketData(a.isin).percentageChange;
          final dayB = getMarketData(b.isin).percentageChange;
          return dayB.compareTo(dayA);
        });
      case PositionSortMode.valueDesc:
        list.sort((a, b) {
          final valA = (a.totalQty ?? 0) * getMarketData(a.isin).activeLast;
          final valB = (b.totalQty ?? 0) * getMarketData(b.isin).activeLast;
          return valB.compareTo(valA);
        });
      case PositionSortMode.symbolAsc:
        list.sort(
          (a, b) => (a.securityCode ?? '')
              .toUpperCase()
              .compareTo((b.securityCode ?? '').toUpperCase()),
        );
    }
    return list;
  }

  // =======================================================
  // 🟢 CORE CALCULATIONS
  // =======================================================

  int getTotalQuantity(PositionModel item) {
    return (item.quantity ?? 0) + (item.intradayBuyQuantity ?? 0);
  }

  double get totalInvestment {
    return positions.data?.fold(0.0, (sum, item) {
          return sum! + (item.totalCost ?? 0.0);
        }) ??
        0.0;
  }

  double get currentPortfolioValue {
    return positions.data?.fold(0.0, (sum, item) {
          var marketData = getMarketData(item.isin);
          int totalQty = item.totalQty ?? 0;
          double marketValue = totalQty.toDouble() * marketData.activeLast;
          return sum! + marketValue;
        }) ??
        0.0;
  }

  double get totalUnrealizedPnL {
    return currentPortfolioValue - totalInvestment;
  }

  double get totalUnrealizedPnLPercentage {
    if (totalInvestment <= 0) return 0.0;
    return (totalUnrealizedPnL / totalInvestment) * 100;
  }

  /// Today's mark-to-market Day P&L across all active holdings:
  /// `Σ (activeLast - previousClose) * totalQty`.
  double get totalDayPnL {
    final data = positions.data;
    if (data == null || data.isEmpty) return 0.0;
    var sum = 0.0;
    for (final item in data) {
      final qty = item.totalQty ?? 0;
      if (qty <= 0) continue;
      final market = getMarketData(item.isin);
      final last = market.activeLast;
      final prev = market.previousClose;
      if (last > 0 && prev > 0) {
        sum += (last - prev) * qty;
      }
    }
    return sum;
  }

  /// Today's Day P&L percentage relative to previous-close portfolio value.
  double get totalDayPnLPercentage {
    final data = positions.data;
    if (data == null || data.isEmpty) return 0.0;
    var daySum = 0.0;
    var prevTotal = 0.0;
    for (final item in data) {
      final qty = item.totalQty ?? 0;
      if (qty <= 0) continue;
      final market = getMarketData(item.isin);
      final last = market.activeLast;
      final prev = market.previousClose;
      if (last > 0 && prev > 0) {
        daySum += (last - prev) * qty;
        prevTotal += prev * qty;
      }
    }
    if (prevTotal <= 0) return 0.0;
    return (daySum / prevTotal) * 100.0;
  }

  /// Total realized P&L booked today across all positions (uses server
  /// `realizedPnl` when present, falling back to [getItemRealizedPnL]).
  double get totalRealizedPnL {
    final data = positions.data;
    if (data == null || data.isEmpty) return 0.0;
    var sum = 0.0;
    for (final item in data) {
      sum += item.realizedPnl ?? getItemRealizedPnL(item);
    }
    return sum;
  }

  /// Holdings grouped by market sector, sorted descending by market value.
  List<SectorAllocationSlice> get sectorAllocation {
    final data = positions.data;
    if (data == null || data.isEmpty) return const [];

    final totals = <String, ({double value, int count})>{};
    var grandTotal = 0.0;
    for (final item in data) {
      final qty = item.totalQty ?? 0;
      if (qty <= 0) continue;
      final market = getMarketData(item.isin);
      final value = qty * market.activeLast;
      if (value <= 0) continue;
      final rawSector = market.sector?.trim();
      final sector = (rawSector != null && rawSector.isNotEmpty)
          ? rawSector
          : 'Other';
      final prev = totals[sector];
      totals[sector] = (
        value: (prev?.value ?? 0.0) + value,
        count: (prev?.count ?? 0) + 1,
      );
      grandTotal += value;
    }
    if (grandTotal <= 0) return const [];

    final slices = totals.entries
        .map(
          (e) => (
            sector: e.key,
            marketValue: e.value.value,
            weightPercent: (e.value.value / grandTotal) * 100.0,
            count: e.value.count,
          ),
        )
        .toList()
      ..sort((a, b) => b.marketValue.compareTo(a.marketValue));
    return slices;
  }

  // Position tab top summary (_TopSummaryDashboard): cost = Σ total_cost
  // (since 2026-11-02, same as [totalInvestment]); market value counts
  // total_qty, which drops after an intraday sell like total_cost does.
  // double get summaryCost {
  //   return positions.data?.fold(0.0, (sum, item) {
  //         int totalQty = item.totalQty ?? 0;
  //         double cost = totalQty * (item.avgPrice ?? 0.0);
  //         return sum! + cost;
  //       }) ??
  //       0.0;
  // }

  double get summaryCost {
    return positions.data?.fold(0.0, (sum, item) {
          double totalQty = item.totalCost ?? 0;
          return sum! + totalQty;
        }) ??
        0.0;
  }

  double get summaryGain {
    return currentPortfolioValue - summaryCost;
  }

  double get summaryGainPercentage {
    double cost = summaryCost;
    if (cost <= 0) return 0.0;
    return (summaryGain / cost) * 100;
  }

  double getItemUnrealizedPnL(PositionModel item) {
    var marketData = getMarketData(item.isin);
    double activeLast = (marketData.activePrice > 0)
        ? marketData.activePrice
        : (marketData.reference ?? 0.0);
    double marketValue = getTotalQuantity(item).toDouble() * activeLast;
    return marketValue - (item.totalCost ?? 0.0);
  }

  double getItemRealizedPnL(PositionModel item) {
    double sellQty = (item.intradaySellQuantity ?? 0).toDouble();
    double sellAvgPrice = item.intradaySellPriceAvg ?? 0.0;
    double buyAvgPrice = item.avgPrice ?? 0.0;

    if (sellQty > 0 && sellAvgPrice > 0 && buyAvgPrice > 0) {
      return sellQty * (sellAvgPrice - buyAvgPrice);
    }
    return 0.0;
  }

  // =======================================================
  // 🟢 WEBSOCKET & CORE LOGIC
  // =======================================================

  void initializePosition() async {
    if (_isInitializing) return;
    final gen = _sessionGeneration;
    _isInitializing = true;
    try {
      var investorCode =
          homeCont.userInfo.userDetail?.investorCode ??
          await _getInvestorCodeFromStorage();
      if (isClosed || gen != _sessionGeneration) return;
      if ((investorCode == null || investorCode.isEmpty) &&
          !homeCont.isUserInfoLoaded) {
        homeCont.getUserInfo();
        await Future.delayed(const Duration(milliseconds: 500));
        if (isClosed || gen != _sessionGeneration) return;
        investorCode =
            homeCont.userInfo.userDetail?.investorCode ??
            await _getInvestorCodeFromStorage();
      }
      var token = await StorageService.read(StorageConstants.token);
      if (isClosed || gen != _sessionGeneration) return;

      if (investorCode == null || investorCode.isEmpty || token == null) {
        isLoading = false;
        isInitialized = false;
        _notifyPositionsChanged();
        return;
      }
      final switchedAccount =
          _connectedInvestorCode != null &&
          _connectedInvestorCode != investorCode;
      if (switchedAccount) {
        positions = PositionResponse();
        _resetLookupCaches();
      }
      if (!webSocketService.isConnected(socketId) || switchedAccount) {
        _connectedInvestorCode = investorCode;
        isLoading = true;
        isInitialized = true;
        _notifyPositionsChanged();
        connectWebSocket(investorCode, token, generation: gen);
      } else {
        isLoading = false;
        isInitialized = true;
        _notifyPositionsChanged();
      }
    } catch (_) {
      if (isClosed || gen != _sessionGeneration) return;
      isLoading = false;
      isInitialized = false;
      _notifyPositionsChanged();
    } finally {
      if (gen == _sessionGeneration) {
        _isInitializing = false;
      }
    }
  }

  Future<String?> _getInvestorCodeFromStorage() async {
    try {
      var userInfoMap = StorageService.getMap(StorageConstants.userInfo);
      if (userInfoMap != null) {
        var userProfile = UserProfile.fromJson(userInfoMap);
        return userProfile.userDetail?.investorCode;
      }
    } catch (_) {}
    return null;
  }

  void connectWebSocket(
    String investorCode,
    String token, {
    int? generation,
  }) async {
    final gen = generation ?? _sessionGeneration;
    try {
      isLoading = true;
      _notifyPositionsChanged();
      final url =
          '${AppConfig.socketBaseUrl}report_position/$investorCode/?token=$token';
      debugLog(() => 'position socket url: $url');
      webSocketService.connect(
        socketId: socketId,
        url: url,
        urlBuilder: () async {
          if (isClosed || gen != _sessionGeneration) return null;
          final freshToken = await StorageService.read(StorageConstants.token);
          if (freshToken == null) return null;
          final activeCode =
              homeCont.userInfo.userDetail?.investorCode ??
              await _getInvestorCodeFromStorage();
          if (activeCode == null || activeCode.isEmpty) return null;
          if (activeCode != investorCode) return null;
          return '${AppConfig.socketBaseUrl}report_position/$activeCode/?token=$freshToken';
        },
        onMessage: (event) {
          if (isClosed || gen != _sessionGeneration) return;
          handleSocketResponse(event);
        },
        onConnected: () {
          if (isClosed || gen != _sessionGeneration) return;
          _onSocketConnected();
        },
        onDisconnected: () {
          if (isClosed || gen != _sessionGeneration) return;
          _onSocketDisconnected();
        },
        onError: (error) {
          if (isClosed || gen != _sessionGeneration) return;
          _onSocketError(error);
        },
      );
    } catch (_) {
      if (isClosed || gen != _sessionGeneration) return;
      isLoading = false;
      _notifyPositionsChanged();
    }
  }

  void _onSocketConnected() {
    isLoading = false;
    _notifyPositionsChanged();
  }

  void _onSocketDisconnected() {
    isLoading = false;
    _notifyPositionsChanged();
  }

  void _onSocketError(dynamic error) {
    isLoading = false;
    _notifyPositionsChanged();
  }

  void handleSocketResponse(String event) {
    try {
      final jsonMap = json.decode(event);
      final messageType = jsonMap["message_type"];
      debugLog(() => "Socket Response position::: $jsonMap");

      if (messageType == 'position') {
        positions = PositionResponse.fromJson(jsonMap);
        _notifyPositionsChanged();
        debugLog(
          () => "Socket Response position: model datt:: ${positions.toJson()}",
        );
      } else if (messageType == 'position_update') {
        final updateResponse = PositionResponse.fromJson(jsonMap);
        _updatePositions(updateResponse);
      }
    } catch (e, stackTrace) {
      debugLog(() => "Error parsing socket response: $e\n$stackTrace");
    }
  }

  void _updatePositions(PositionResponse updateData) {
    if (updateData.data == null || updateData.data!.isEmpty) return;

    List<PositionModel> updatedList = List.from(positions.data ?? []);

    for (var updatedItem in updateData.data!) {
      var index = updatedItem.id != null
          ? updatedList.indexWhere((item) => item.id == updatedItem.id)
          : -1;
      if (index == -1) {
        final targetIsin = _normalizeIsin(updatedItem.isin);
        if (targetIsin.isNotEmpty) {
          index = updatedList.indexWhere(
            (item) => _normalizeIsin(item.isin) == targetIsin,
          );
        }
      }
      if (index == -1) {
        final targetCode = _normalizeCode(updatedItem.securityCode);
        if (targetCode.isNotEmpty) {
          index = updatedList.indexWhere(
            (item) => _normalizeCode(item.securityCode) == targetCode,
          );
        }
      }

      if (index != -1) {
        // Purono item ti nilam
        final oldItem = updatedList[index];

        // Old item er sathe notun update asha field gulo merge korchi
        updatedList[index] = oldItem.copyWith(
          id: updatedItem.id,
          investorName: updatedItem.investorName,
          clientCode: updatedItem.clientCode,
          securityCode: updatedItem.securityCode,
          isin: updatedItem.isin,
          initialQuantity: updatedItem.initialQuantity,
          quantity: updatedItem.quantity,
          totalCost: updatedItem.totalCost,
          avgPrice: updatedItem.avgPrice,
          sellablePosition: updatedItem.sellablePosition,
          intradayBuyQuantity: updatedItem.intradayBuyQuantity,
          intradayBuyPriceAvg: updatedItem.intradayBuyPriceAvg,
          intradaySellQuantity: updatedItem.intradaySellQuantity,
          intradaySellPriceAvg: updatedItem.intradaySellPriceAvg,
          realizedPnl: updatedItem.realizedPnl,
          totalQty: updatedItem.totalQty,
        );
      } else {
        // Notun position asle list e add hobe
        updatedList.add(updatedItem);
      }
    }

    positions = positions.copyWith(data: updatedList);
    _notifyPositionsChanged();
  }

  /// Per-event-loop O(1) ISIN index over `portfolioFeed.quotes`.
  /// Built once on first lookup in a frame/calculation turn and cleared at the
  /// end of the microtask so direct list mutations never see stale entries.
  Map<String, MarketModel>? _isinMarketIndex;

  Map<String, MarketModel> _ensureIsinMarketIndex() {
    final existing = _isinMarketIndex;
    if (existing != null) return existing;

    final map = <String, MarketModel>{};
    final fallback = <String, MarketModel>{};
    for (final market in homeCont.portfolioFeed.quotes) {
      final code = _normalizeIsin(market.isinCode);
      if (code.isEmpty) continue;
      final group = (market.group ?? '').trim().toUpperCase();
      if (group == 'PUBLIC' || group == 'SPUBLIC') {
        map.putIfAbsent(code, () => market);
      } else {
        fallback.putIfAbsent(code, () => market);
      }
    }
    for (final entry in fallback.entries) {
      map.putIfAbsent(entry.key, () => entry.value);
    }
    _isinMarketIndex = map;
    scheduleMicrotask(() => _isinMarketIndex = null);
    return map;
  }

  /// Price of a holding from the shown exchange's feed (DSE: marketList, as
  /// before; CSE selected: the CSE feed — user decision 2026-10-24).
  MarketModel getMarketData(String? isin) {
    if (isin == null) return MarketModel();
    final key = _normalizeIsin(isin);
    if (key.isEmpty) return MarketModel();
    return _ensureIsinMarketIndex()[key] ?? MarketModel();
  }

  double calculationMarketValuePercentage({
    required double last,
    required double? reference,
  }) {
    if (reference == null || reference == 0.0 || last <= 0.0) return 0.0;
    return ((last - reference) / reference) * 100;
  }

  void _resetLookupCaches() {
    _indexedPositionsRef = null;
    _saleableByIsin = const {};
    _saleableByCode = const {};
    _positionByIsin = const {};
    _positionByCode = const {};
    _isinMarketIndex = null;
  }

  /// Logout: close the socket and drop this account's holdings, so the next
  /// login (maybe another account) never sees them and loads its own.
  void clearForLogout() {
    _sessionGeneration++;
    _initTimer?.cancel();
    _initTimer = null;
    _isInitializing = false;
    _connectedInvestorCode = null;
    positions = PositionResponse();
    _resetLookupCaches();
    searchQuery = '';
    sortByProfit = false;
    sortMode = PositionSortMode.defaultOrder;
    closeWebSocket();
  }

  void closeWebSocket() {
    webSocketService.disconnect(socketId);
    isLoading = false;
    isInitialized = false;
    _notifyPositionsChanged();
  }

  @override
  void onClose() {
    _initTimer?.cancel();
    _initTimer = null;
    closeWebSocket();
    super.onClose();
  }
}
