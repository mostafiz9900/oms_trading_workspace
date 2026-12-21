import 'dart:async';
import 'dart:convert';

import '../../../data/models/response/order_alert_model.dart';
import '/app/modules/quote/controllers/historical_volume_controller.dart';

import '/app/modules/portfolio/controllers/position_controller.dart';
import '../../watchlist/data/fav_target_alert_service.dart';

import 'package:broker_config/broker_config.dart' show StockExchange;
import 'package:material_ui/material_ui.dart' hide Actions;
import 'package:getxify/getxify.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../data/models/request/add_fav_item_request.dart'
    show AddFavItemRequest;
import '../../../data/models/market_identifier.dart'
    show MarketIdentifier, marketIdentifierFromJson, sameMarketOrderBook;
import '../../../data/models/response/fav_market_response.dart'
    show FavMarketResponse;
import '../../../data/models/response/market_depth_model.dart'
    show MarketDepthData, MarketDepthModel;
import '../../../data/services/market_statistics_aggregator.dart'
    show MarketStatisticsAggregator;
import '../../../data/repositories/market_favorites_repository.dart'
    show MarketFavoritesRepository;
import '../../../data/services/market_sector_filter_store.dart'
    show MarketSectorFilterStore;
import '../../../data/services/market_sector_summary_aggregator.dart'
    show MarketSectorSummaryAggregator;
import '../../../data/services/market_snapshot_analytics.dart'
    show MarketSnapshotAnalytics;
import '../../../data/models/response/sector_data_model.dart'
    show SectorDataModel;
import '../../../data/models/response/market_tick_message.dart'
    show MarketTickKind, MarketTickMessage;
import '../../../data/services/market_tick_store.dart' show MarketTickStore;
import '../../../data/services/market_listing_matcher.dart'
    show MarketListingMatcher;

import 'package:syncfusion_flutter_charts/charts.dart';

import '/app/data/models/request/update_order_holder.dart';
import '../../../core/utils/extensions/market_model_extensions.dart';
import '../../../core/utils/functions/network_util.dart';
import '../../../core/utils/helpers/app_helper.dart';
import '../../../core/utils/helpers/hex_color.dart';
import '../../../core/utils/helpers/log_helper.dart';
import '../../../core/utils/helpers/update_throttle.dart';
import '../../../core/values/app_config.dart';
import '../../../data/services/exchange_service.dart';
import '../../../core/values/colors.dart';
import '../../../core/values/constants.dart';
import '../../../core/values/space.dart';
import '../../../core/values/storage.dart';
import '../../../data/enums/app_enum.dart';
import '../../../data/models/order_confirm_holder.dart';
import '../../../data/models/request/order_confirm_request.dart';
import '../../../data/models/response/favourite_model.dart';
import '../../../data/models/response/index_model.dart';
import '../../../data/models/response/market_model.dart';
import '../../../data/models/response/news_model.dart';
import '../../../data/models/response/time_sales_model.dart';
import '../../../data/models/response/user_order.dart';
import '../../../data/models/response/user_profile.dart';
import '../../../data/repositories/home_repository.dart';
import '../../../data/services/session_cleanup.dart';
import '../../../data/services/socket_db_service.dart';
import '../../../data/services/storage_service.dart';
import '../../../global_provider.dart';
import '../../global_search/controllers/global_search_controller.dart';
import '../../../routes/app_routes.dart';
import '../../../data/models/marquee_holder.dart';
import '../../../data/services/cse_market_service.dart';
import '../../../data/services/market_feed_view.dart';

import '../../../data/models/response/companies_model.dart';
import '../../../data/models/response/dividend_model.dart';
import '../../../data/models/response/eps_model.dart';
import '../../../data/models/response/order_status_details_model.dart';
import '../../../data/models/response/user_balance.dart';
import '../../../data/services/market_socket_service.dart';
import '../../../core/values/biometric_config.dart';
import '../../../data/models/biometric_account.dart';
import '../../../data/services/biometric_key_store.dart';
import '../../auth/controllers/biometric_controller.dart';
import '../../auth/controllers/token_controller.dart';
import '../../orders/views/order_status_details_view.dart';
import '../../market/controllers/companies_controller.dart';
import '../../market/controllers/market_index_controller.dart';
import '../../watchlist/controllers/watchlist_controller.dart';

part 'home/home_state.dart';
part 'home/socket_mixin.dart';
part 'home/market_feed_mixin.dart';
part 'home/index_mixin.dart';
part 'home/time_sales_mixin.dart';
part 'home/market_depth_mixin.dart';
part 'home/fav_market_mixin.dart';
part 'home/trade_mixin.dart';
part 'home/order_list_mixin.dart';
part 'home/portfolio_mixin.dart';
part 'home/quote_mixin.dart';
part 'home/navigation_mixin.dart';
part 'home/account_mixin.dart';

final userInfoProvider = Provider<UserProfile>((ref) {
  printLog('user profile:: ');
  var res = StorageService.getMap(StorageConstants.userInfo);
  // Guest mode / after logout there is no stored profile; `res!` threw.
  UserProfile? user = res == null ? UserProfile() : UserProfile.fromJson(res);
  printLog(user.toJson());
  printLog('user profile:: ');
  return user;
});

final watchListOnProvider = NotifierProvider<WatchListOnNotifier, bool>(
  () => WatchListOnNotifier(),
);

class WatchListOnNotifier extends Notifier<bool> {
  @override
  bool build() {
    return true;
  }

  void changeValue(bool value) => state = value;
}

/// Home screen controller. State is in [HomeState]; each mixin holds the logic
/// for one view (see `home/`). This class only wires the lifecycle.
class HomeController extends HomeState
    with
        HomeSocketMixin,
        MarketFeedMixin,
        MarketIndexMixin,
        TimeSalesMixin,
        MarketDepthMixin,
        FavMarketMixin,
        TradeMixin,
        OrderListMixin,
        PortfolioMixin,
        QuoteMixin,
        HomeNavigationMixin,
        AccountMixin {
  HomeController({required super.homeRepository});

  /// The HomeController in use, or null while none is alive (after logout,
  /// before login builds the next one). Never creates one, so a controller
  /// that outlives Home cannot start a Home (and its sockets) on Login.
  static HomeController? get live {
    if (!Get.isRegistered<HomeController>() ||
        Get.isPrepared<HomeController>()) {
      return null;
    }
    final home = Get.find<HomeController>();
    return home.isClosed ? null : home;
  }

  @override
  void onInit() async {
    super.onInit();
    // DSE/CSE switch: reload the market feed of the chosen exchange.
    if (Get.isRegistered<ExchangeService>()) {
      final exchangeService = Get.find<ExchangeService>();
      _exchangeWorker = ever(exchangeService.selected, (_) {
        reloadMarketForExchange();
      });
      for (final scope in ExchangeScope.values.where(
        (scope) => scope != ExchangeScope.quoteTrade,
      )) {
        _scopeExchangeWorkers.add(
          ever(exchangeService.selection(scope), (_) {
            _onScopedExchangeChanged(scope);
          }),
        );
      }
    }
    printLog('home repository :: ${homeRepository.hashCode}');
    if (Get.arguments != null) {
      currentIndex = Get.arguments;
      update();
    }
    printLog('home controller initialized:: on init');
    _firstDataLoaded = false;
    initConnect();
    // যেকোনো ফিল্ডে চেঞ্জ আসলে ক্যালকুলেশন ট্রিগার হবে
    disclosedQtyTextEditField = TextEditingController();
    qtyTextEditField = TextEditingController();
    minQtyTextEditField = TextEditingController();
    tradPriceTextEditField = TextEditingController();
    tradePriceFocusNode = FocusNode();
    update();
  }

  @override
  Future<void> onReady() async {
    super.onReady();
    reloadHome();
    qtyTextEditField.addListener(calculateTotal);
    tradPriceTextEditField.addListener(calculateTotal);
    final container = ProviderContainer();
    var value = container.read(orderTypeProvider);
    selectOrderType = value.first;
    var types = container.read(typeProvider);
    selectType = types.first;
    var validity = container.read(validityProvider);
    selectValidity = validity.first;
    container.dispose();
    marketIndexController.loadData('${newArr?.sn}');
    update();
    update(['total_amount_update']);
    printLog("on ready home controller");
  }

  /// How long after [onClose] the order form fields are disposed.
  static const fieldsDisposeDelay = Duration(seconds: 1);

  @override
  void onClose() {
    _exchangeWorker?.dispose();
    for (final worker in _scopeExchangeWorkers) {
      worker.dispose();
    }
    _marketUpdateTimer?.cancel();
    _indexUpdateTimer?.cancel();
    _orderResponseTimer?.cancel();
    _orderListRefreshTimer?.cancel();
    _cancelFavPendingWork();
    _inFlightOrderActions.clear();
    _timeSalesThrottle.cancel();
    _marketDepthThrottle.cancel();
    disconnect();
    // Login / logout delete this controller and then replace the Home route;
    // the old Home (its Trade fields) stays on screen during the route
    // transition (~300 ms, longer with a slow frame). Disposing the fields
    // before it is gone threw "TextEditingController was used after being
    // disposed", so wait until the transition is over.
    // Do NOT call _disconnectAll() again here — disconnect() already closed
    // this controller's sockets synchronously above, and calling it 1s later
    // would kill the next user's newly opened sockets on fast re-login.
    Future.delayed(fieldsDisposeDelay, () {
      tradePriceFocusNode.dispose();
      disclosedQtyTextEditField.dispose();
      qtyTextEditField.dispose(); // শুধুমাত্র একবার কল হবে ✅
      minQtyTextEditField.dispose();
      tradPriceTextEditField.dispose();
      searchTextEditCont.dispose();
      watchlistTextEditField.dispose();
    });

    super.onClose();
  }

  void _onScopedExchangeChanged(ExchangeScope scope) {
    switch (scope) {
      case ExchangeScope.quoteTrade:
        break;
      case ExchangeScope.market:
        update([
          'marketList',
          'marquee',
          'marketListByGainer',
          'marketListByShareType',
          'sectorListUpdate',
          'sectorSummary',
          'distributionChartUpdate',
        ]);
        break;
      case ExchangeScope.watchlist:
        if (Get.isRegistered<WatchListController>()) {
          Get.find<WatchListController>().applyFilters();
        }
        break;
      case ExchangeScope.favorites:
        onFavoritesExchangeChanged();
        break;
      case ExchangeScope.portfolio:
        if (Get.isRegistered<PositionController>()) {
          Get.find<PositionController>().update();
        }
        if (selectedInstrument != 'All') {
          selectedInstrument = 'All';
        }
        update([AppConstants.orderList]);
        break;
      case ExchangeScope.topShare:
        break;
      case ExchangeScope.search:
        onSearchFeedFlushed();
        break;
    }
  }

  void onSearchFeedFlushed() {
    if (Get.isRegistered<GlobalSearchController>()) {
      Get.find<GlobalSearchController>().syncLiveData();
    }
  }

  // Toggle sorting order

  @override
  void onResumed() {
    printLog("▶️ App resumed (GetX Lifecycle) → Reconnecting Sockets");
    initConnect();
    reloadHome();
  }

  @override
  void onPaused() {
    printLog(
      "⏸️ App paused (GetX Lifecycle) → Closing Sockets to save battery",
    );
    disconnect();
  }

  @override
  void onDetached() {
    printLog('⏹️ App detached ::::');
    disconnect();
  }

  @override
  void onHidden() {
    printLog('👁️‍🗨️ App hidden ::::');
  }

  @override
  void onInactive() {
    printLog('💤 App Inactive ::::');
  }
}
