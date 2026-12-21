import 'package:broker_config/broker_config.dart';
import 'package:getxify/getxify.dart';

import '../../modules/watchlist/data/fav_target_note_store.dart';
import 'exchange_service.dart';
import 'storage_service.dart';
import '../models/market_identifier.dart';

/// Last searched stocks (by order book id), kept per exchange and per signed-in
/// account: the same order book id can be another stock on DSE and CSE, and
/// User A's search history must never appear for User B or Guest.
class RecentSearchService extends GetxService {
  static RecentSearchService get to => Get.find();

  final Map<StockExchange, List<MarketIdentifier>> _recentByExchange = {
    for (final exchange in StockExchange.values) exchange: <MarketIdentifier>[],
  };
  String? _loadedScope;

  /// Recent order book ids of the selected exchange, newest first.
  List<MarketIdentifier> get recentOrderBookIds {
    _ensureScopeSynced();
    return _recentByExchange[ExchangeService.currentFor(ExchangeScope.search)]!;
  }

  /// DSE keeps the original key for guest/unscoped storage, and appends the
  /// signed-in account scope when authenticated so accounts stay isolated.
  static String storageKey(StockExchange exchange, {String? userScope}) {
    final base = switch (exchange) {
      StockExchange.dse => 'recent_search_ids',
      StockExchange.cse => 'recent_search_ids_cse',
    };
    final scope = userScope ?? FavTargetNoteStore.activeUserScope();
    return scope.isEmpty ? base : '${base}_$scope';
  }

  @override
  void onInit() {
    super.onInit();
    _loadRecentSearchesSync();
  }

  void _ensureScopeSynced() {
    final activeScope = FavTargetNoteStore.activeUserScope();
    if (_loadedScope == activeScope) return;
    _loadRecentSearchesSync(scope: activeScope);
  }

  void _loadRecentSearchesSync({String? scope}) {
    final activeScope = scope ?? FavTargetNoteStore.activeUserScope();
    _loadedScope = activeScope;
    for (final exchange in StockExchange.values) {
      final savedData = StorageService.readSync<dynamic>(
        storageKey(exchange, userScope: activeScope),
      );
      if (savedData is List) {
        _recentByExchange[exchange] = savedData
            .map(marketIdentifierFromJson)
            .whereType<MarketIdentifier>()
            .toList();
      } else {
        _recentByExchange[exchange] = <MarketIdentifier>[];
      }
    }
  }

  /// Reloads recent searches for the active session on logout / login switch.
  void onSessionChanged() {
    _loadedScope = null;
    _loadRecentSearchesSync();
  }

  void addToRecentSearch(MarketIdentifier orderBook) {
    final recent = recentOrderBookIds;
    recent.removeWhere((id) => id == orderBook);
    recent.insert(0, orderBook);

    if (recent.length > 10) {
      recent.removeLast();
    }

    StorageService.save(
      storageKey(ExchangeService.currentFor(ExchangeScope.search)),
      recent,
    );
  }

  void clearRecentSearches() {
    recentOrderBookIds.clear();
    StorageService.remove(
      storageKey(ExchangeService.currentFor(ExchangeScope.search)),
    );
  }
}
