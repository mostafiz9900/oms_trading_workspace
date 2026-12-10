import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

import '../../../core/utils/extensions/market_model_extensions.dart';
import '../../../core/utils/helpers/single_open_guard.dart';
import '../../../data/models/market_identifier.dart';
import '../../../data/models/response/market_model.dart';
import '../views/global_search_view.dart';
import '../../home/controllers/home_controller.dart';
import '../../../data/services/recent_search_service.dart';
import '../../../data/services/cse_market_service.dart';
import '../../../data/services/exchange_service.dart';

class GlobalSearchController extends GetxController {
  List<MarketModel> filteredItems = [];

  String currentSearchQuery = '';

  // Sorting Variables
  String currentSortCategory = 'A-Z';
  String currentSortOrder = 'ASC';

  // View Mode Variables
  String currentViewMode = 'Default';
  final List<String> viewModes = ['Default', 'Small', 'Classic'];

  // 🚀 Service-কে কল করার শর্টকাট
  RecentSearchService get recentService => RecentSearchService.to;

  // মেইন লাইভ ডাটা (stocks of the shown exchange; on DSE: marketList)
  List<MarketModel> get _validHomeData {
    final rawList = Get.find<HomeController>().searchFeed.quotes
        .cast<MarketModel>();
    return rawList.where((m) => m.group == "PUBLIC").toList();
  }

  Worker? _exchangeWorker;
  Worker? _cseWorker;

  /// Recent searches with their live quotes, rebuilt with the results
  /// ([searchData]). It used to be a getter that filtered the whole feed
  /// once per recent id, and the screen read it several times per build and
  /// once per row, on every feed flush: the screen slowed down and could hang.
  List<MarketModel> recentSearches = [];

  List<MarketModel> _liveRecent(List<MarketModel> valid) {
    final byOrderBook = <MarketIdentifier, MarketModel>{};
    for (final m in valid) {
      final ob = m.orderBook;
      if (ob != null) byOrderBook.putIfAbsent(ob, () => m);
    }
    return [
      for (final id in recentService.recentOrderBookIds) ?byOrderBook[id],
    ];
  }

  @override
  void onInit() {
    super.onInit();
    syncLiveData();
    if (Get.isRegistered<ExchangeService>()) {
      _exchangeWorker = ever(
        Get.find<ExchangeService>().selection(ExchangeScope.search),
        (_) => syncLiveData(),
      );
    }
    if (Get.isRegistered<CseMarketService>()) {
      _cseWorker = ever<List<MarketModel>>(
        Get.find<CseMarketService>().quotes,
        (_) {
          if (CseMarketService.isShownFor(ExchangeScope.search)) {
            syncLiveData();
          }
        },
      );
    }
  }

  @override
  void onClose() {
    _exchangeWorker?.dispose();
    _cseWorker?.dispose();
    super.onClose();
  }

  /// Set while a refresh ran in this event-loop turn: one CSE flush calls
  /// this twice (the quotes worker and HomeController), so the second
  /// filter + sort of the whole feed is skipped.
  bool _syncedThisTurn = false;

  void syncLiveData() {
    if (_syncedThisTurn) return;
    _syncedThisTurn = true;
    scheduleMicrotask(() => _syncedThisTurn = false);
    searchData(currentSearchQuery);
  }

  // Update Methods
  void updateSortCategory(String category) {
    currentSortCategory = category;
    searchData(currentSearchQuery);
  }

  void updateSortOrder(String order) {
    currentSortOrder = order;
    searchData(currentSearchQuery);
  }

  void updateViewMode(String mode) {
    currentViewMode = mode;
    update(['searchList', 'viewModeDropdown']);
  }

  void searchData(String query) {
    currentSearchQuery = query;

    final valid = _validHomeData;
    final q = query.toLowerCase();
    filteredItems = valid.where((item) {
      bool matchesSearch =
          query.isEmpty || item.displayName.toLowerCase().contains(q);
      return matchesSearch;
    }).toList();
    recentSearches = _liveRecent(valid);

    filteredItems.sort((a, b) {
      int result = 0;
      switch (currentSortCategory) {
        case 'A-Z':
          result = a.displayName.compareTo(b.displayName);
          break;
        case 'Change(%)':
          result = a.percentageChange.compareTo(b.percentageChange);
          break;
        case 'Value':
          result = (a.val ?? 0.0).compareTo(b.val ?? 0.0);
          break;
        case 'Volume':
          result = (a.volume ?? 0).compareTo(b.volume ?? 0);
          break;
        case 'Trade':
          result = (a.trades ?? 0).compareTo(b.trades ?? 0);
          break;
        case 'Price':
          result = a.activePrice.compareTo(b.activePrice);
          break;
        case 'Paidup':
          result = (a.sp ?? 0).compareTo(b.sp ?? 0);
          break;
        default:
          result = a.displayName.compareTo(b.displayName);
      }
      return currentSortOrder == 'ASC' ? result : -result;
    });

    if (query.isNotEmpty && currentSortCategory == 'A-Z') {
      filteredItems.sort((a, b) {
        final String nameA = a.displayName.toLowerCase();
        final String nameB = b.displayName.toLowerCase();
        final String q = query.toLowerCase();

        if (nameA.startsWith(q) && !nameB.startsWith(q)) return -1;
        if (!nameA.startsWith(q) && nameB.startsWith(q)) return 1;
        return 0;
      });
    }

    update([
      'searchList',
      'sortCategoryDropdown',
      'sortOrderDropdown',
      'viewModeDropdown',
    ]);
  }

  void addToRecent(MarketModel item) {
    if (item.orderBook == null) return;
    recentService.addToRecentSearch(item.orderBook!);
    recentSearches = _liveRecent(_validHomeData);
  }

  void clearRecent() {
    recentService.clearRecentSearches();
    recentSearches = [];
    update(['searchList']);
  }
}

class SearchHelper {
  /// Busy from the first tap until the search screen is closed: fast repeated
  /// taps used to push several search screens, each replacing the one
  /// GlobalSearchController, so closing one broke (or froze) the others.
  static final SingleOpenGuard _guard = SingleOpenGuard();

  static bool get isOpen => _guard.isBusy;

  static Future<MarketModel?> open({bool syncQuoteTradeExchange = true}) =>
      _guard.run(() => _open(syncQuoteTradeExchange: syncQuoteTradeExchange));

  static Future<MarketModel?> _open({required bool syncQuoteTradeExchange}) async {
    final selectedItem = await Get.to(
      () => const GlobalSearchScreen(),
      transition: Transition.downToUp,
      curve: Curves.easeOutQuart,
      duration: const Duration(milliseconds: 250),
      bindings: [
        Binding.builder(() {
          Get.put(GlobalSearchController());
        }),
      ],
    );

    if (syncQuoteTradeExchange &&
        selectedItem is MarketModel &&
        Get.isRegistered<ExchangeService>()) {
      final exchange = Get.find<ExchangeService>().exchangeFor(
        ExchangeScope.search,
      );
      Get.find<ExchangeService>().select(
        exchange,
        scope: ExchangeScope.quoteTrade,
      );
    }
    return selectedItem as MarketModel?;
  }
}
