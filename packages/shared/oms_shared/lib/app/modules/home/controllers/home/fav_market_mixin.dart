part of '../home_controller.dart';

/// Favourite lists for fav_market_view.
mixin FavMarketMixin on HomeState {
  /// Scoped GetBuilder ID for live Favourites list + Mini Pulse updates so
  /// 500ms ticks redraw only the Favourites tab without rebuilding HomeView.
  static const String favListUpdateId = 'fav_market_list';
  /// Changes the favorite cat ID to the provided value and updates the state.
  ///
  /// This method sets the `selectFavCatId` to the given `id`, calls the `update`
  /// method to refresh the state, and logs the new favorite cat ID.
  ///
  /// @param id The new favorite cat ID to be set.
  void changeFavCatId(int id) {
    selectFavCatId = id;
    update();
    printLog(selectFavCatId);
  }

  Future<void> createFavCategory() async {
    if (await NetworkUtil.checkInternetConnection()) {
      isCreateFavCat = true;
      update();
      final res = await marketFavoritesRepository.createFavCategory(
        watchlistTextEditField.text.trim(),
      );
      printLog(res?.success);
      if (res?.success == true) {
        FocusManager.instance.primaryFocus?.unfocus();
        watchlistTextEditField.clear();
        isCreateFavCat = false;
        update();
        getFavCategory();
        Get.back();
      } else {
        Helpers.snackbarForErorr2(bodyText: res?.errorMessage ?? "");
        isCreateFavCat = false;
        update();
      }
    } else {
      NetworkUtil.networkErrorMessage();
      isCreateFavCat = false;
      update();
    }
  }

  Future<void> updateFavTableName() async {
    if (await NetworkUtil.checkInternetConnection()) {
      isCreateFavCat = true;
      update();
      final res = await marketFavoritesRepository.updateFavTableName(
        selectedTableId,
        watchlistTextEditField.text.trim(),
      );
      printLog(res?.success);
      if (res?.success == true) {
        FocusManager.instance.primaryFocus?.unfocus();
        watchlistTextEditField.clear();
        isCreateFavCat = false;
        update();
        getFavCategory();
        Get.back();
        Helpers.snackBarForSuccess2(bodyText: res?.data ?? "");
      } else {
        Helpers.snackbarForErorr2(bodyText: res?.errorMessage ?? "");
        isCreateFavCat = false;
        update();
      }
    } else {
      NetworkUtil.networkErrorMessage();
      isCreateFavCat = false;
      update();
    }
  }

  Future<void> deleteFavTable() async {
    if (await NetworkUtil.checkInternetConnection()) {
      isCreateFavCat = true;
      update();
      final res = await marketFavoritesRepository.deleteFavTable(
        selectedTableId,
      );
      printLog(res?.success);
      if (res?.success == true) {
        watchlistTextEditField.clear();
        isCreateFavCat = false;
        update();
        getFavCategory();
        Get.back();
        Helpers.snackBarForSuccess2(bodyText: res?.data ?? "");
      } else {
        Helpers.snackbarForErorr2(bodyText: res?.errorMessage ?? "");
        isCreateFavCat = false;
        update();
      }
    } else {
      NetworkUtil.networkErrorMessage();
      isCreateFavCat = false;
      update();
    }
  }

  Future<void> addMarketDataToFav(
    AddFavItemRequest requestData, {
    bool closeSheet = true,
  }) async {
    if (await NetworkUtil.checkInternetConnection()) {
      isAddFavCat = true;
      update();
      final res = await marketFavoritesRepository.addMarketDataToFav(
        requestData,
      );
      printLog('res?.data?.toMap()');
      if (res?.success == true) {
        selectFavCatId = 0;
        isAddFavCat = false;
        update();
        if (closeSheet) Get.back();
        Helpers.snackBarForSuccess2(bodyText: '${res?.data}');
        getFavoriteAllMarketData();
        if (requestData.tableId == selectedTableId && selectedTableId != 0) {
          getFavMarketData(selectedTableId);
        }
      } else {
        Helpers.snackbarForErorr2(bodyText: '${res?.errorMessage}');
        printLog('set forget password error :: ${res?.errorMessage}');
        isAddFavCat = false;
        update();
      }
    } else {
      NetworkUtil.networkErrorMessage();
      isAddFavCat = false;
      update();
    }
  }

  int _favTableLoadSeq = 0;

  Future<void> getFavMarketData(int tableId) async {
    final gen = _sessionGeneration;
    if (await NetworkUtil.checkInternetConnection()) {
      if (isClosed || gen != _sessionGeneration) return;
      final seq = ++_favTableLoadSeq;
      loadingFav = true;
      update();
      final res = await marketFavoritesRepository.favMarketData(tableId);
      if (isClosed || gen != _sessionGeneration || seq != _favTableLoadSeq) {
        return;
      }
      printLog(res?.success);
      if (res?.success == true) {
        favMarketData = List<FavMarketResponse>.from(
          res?.data ?? const <FavMarketResponse>[],
        );
        favMarketParseList = parseFavMarketList(
          marketList: favoritesFeed.quotes,
          favMarketData: favMarketData,
        );
        loadingFav = false;
        update();
      } else {
        Helpers.snackbarForErorr2(bodyText: '${res?.errorMessage}');
        printLog('get Fav Market Data error :: ${res?.errorMessage}');
        loadingFav = false;
        update();
      }
    } else {
      if (isClosed || gen != _sessionGeneration) return;
      NetworkUtil.networkErrorMessage();
      loadingFav = false;
      update();
    }
  }

  @override
  Future<void> getFavoriteAllMarketData() async {
    final gen = _sessionGeneration;
    if (await NetworkUtil.checkInternetConnection()) {
      if (isClosed || gen != _sessionGeneration) return;
      final res = await marketFavoritesRepository.favoriteAllMarketData();
      if (isClosed || gen != _sessionGeneration) return;
      if (res?.success == true) {
        favAllMarketData = List<FavMarketResponse>.from(
          res?.data ?? const <FavMarketResponse>[],
        );
        update();
        update(['fav_status']);
        // Watch List & Global Search rows show the heart from isFav(); those
        // screens redraw through their own controllers, not a bare update().
        if (Get.isRegistered<WatchListController>()) {
          Get.find<WatchListController>().update(['watchListUI']);
        }
        if (Get.isRegistered<GlobalSearchController>()) {
          Get.find<GlobalSearchController>().update(['searchList']);
        }
      }
    } else {
      if (isClosed || gen != _sessionGeneration) return;
      NetworkUtil.networkErrorMessage();
    }
  }

  bool isFav(MarketIdentifier orderBookId) {
    if (favAllMarketData.isEmpty) {
      return false;
    }
    return favAllMarketData.any(
      (fav) => marketIdentifierFromJson(fav.oderBook) == orderBookId,
    );
  }

  /// All favourite records across watchlists matching [orderBookId].
  List<FavMarketResponse> favEntriesFor(MarketIdentifier orderBookId) {
    if (favAllMarketData.isEmpty) return const [];
    return favAllMarketData
        .where((fav) => marketIdentifierFromJson(fav.oderBook) == orderBookId)
        .toList(growable: false);
  }

  /// Matching favourite record for [orderBookId] inside [tableId], if saved.
  FavMarketResponse? favEntryInTable(
    MarketIdentifier orderBookId,
    int tableId,
  ) {
    if (favAllMarketData.isEmpty || tableId <= 0) return null;
    for (final fav in favAllMarketData) {
      if (fav.tableId == tableId &&
          marketIdentifierFromJson(fav.oderBook) == orderBookId) {
        return fav;
      }
    }
    return null;
  }

  Future<void> unfavoriteMarketData(
    int favId, {
    bool closeSheet = true,
  }) async {
    if (await NetworkUtil.checkInternetConnection()) {
      loadingFav = true;
      isAddFavCat = true;
      update();
      final res = await marketFavoritesRepository.unfavoriteMarketData(favId);
      printLog(res?.success);
      if (res?.success == true) {
        favAllMarketData.removeWhere((fav) => fav.id == favId);
        favMarketData.removeWhere((fav) => fav.id == favId);
        favMarketParseList.removeWhere((m) => m.fvbId == favId);
        loadingFav = false;
        isAddFavCat = false;
        update();
        update(['fav_status', favListUpdateId]);
        if (Get.isRegistered<WatchListController>()) {
          Get.find<WatchListController>().update(['watchListUI']);
        }
        if (Get.isRegistered<GlobalSearchController>()) {
          Get.find<GlobalSearchController>().update(['searchList']);
        }
        if (closeSheet) Get.back();
        if (selectedTableId != 0) {
          getFavMarketData(selectedTableId);
        }
        getFavoriteAllMarketData();
        Helpers.snackBarForSuccess2(bodyText: '${res?.data}');
      } else {
        if (closeSheet) Get.back();
        Helpers.snackbarForErorr2(bodyText: '${res?.errorMessage}');
        printLog('get Fav Market Data error :: ${res?.errorMessage}');
        loadingFav = false;
        isAddFavCat = false;
        update();
      }
    } else {
      NetworkUtil.networkErrorMessage();
      loadingFav = false;
      isAddFavCat = false;
      update();
    }
  }

  List<MarketModel> parseFavMarketList({
    required List<FavMarketResponse> favMarketData,
    required List<MarketModel> marketList,
  }) {
    // map করে দ্রুত lookup করার জন্য
    final favMap = {
      for (var fav in favMarketData) "${fav.ticker}_${fav.oderBook}": fav,
    };

    // market list থেকে শুধু সেগুলো রাখবো যেগুলো fav এর সাথে match করে
    final favMarketParseList = marketList
        .where((market) {
          final key = "${market.ticker}_${market.orderBook}";
          return favMap.containsKey(key);
        })
        .map((market) {
          final fav = favMap["${market.ticker}_${market.orderBook}"]!;
          // চাইলে merge করতে পারো
          return market.copyWith(
            group: fav.group,
            fvbId: fav.id,
            orderBook: marketIdentifierFromJson(fav.oderBook),
          );
        })
        .toList();

    return favMarketParseList;
  }

  /// Open for a short while after a DSE/CSE switch: the favourites are
  /// re-matched against the new feed as it fills (over a few flushes).
  /// Otherwise they stay a snapshot, as before.
  Timer? _favRebuildWindow;

  @override
  void _cancelFavPendingWork() {
    _favTableLoadSeq++;
    _favRebuildWindow?.cancel();
    _favRebuildWindow = null;
  }

  void onFavoritesExchangeChanged() {
    favMarketParseList = [];
    _favRebuildWindow?.cancel();
    _favRebuildWindow = Timer(QuoteMixin.exchangeViewStabilityWindow, () {});
    _rebuildFavAfterExchangeSwitch();
    if (currentIndex == _favTab) update();
  }

  void onFavoritesFeedFlushed() {
    if (favMarketData.isEmpty) return;
    if (_favRebuildWindow?.isActive != true && currentIndex != _favTab) return;
    favMarketParseList = parseFavMarketList(
      marketList: favoritesFeed.quotes,
      favMarketData: favMarketData,
    );
    _redrawFavIfShown();
  }

  /// Favourites tab index in HomeView.
  static const _favTab = 3;

  /// Redraws only the Favourites list & pulse card while Favourites is open
  /// (never triggers a bare HomeView 6-tab rebuild on 500ms ticks).
  void _redrawFavIfShown() {
    if (currentIndex == _favTab) update([favListUpdateId]);
  }

  @override
  void _rebuildFavAfterExchangeSwitch() {
    if (favMarketData.isEmpty) return;
    final favOnDse =
        ExchangeService.currentFor(ExchangeScope.favorites) ==
        StockExchange.dse;
    if (_favRebuildWindow?.isActive != true &&
        !(currentIndex == _favTab && favOnDse)) {
      return;
    }
    favMarketParseList = parseFavMarketList(
      marketList: favoritesFeed.quotes,
      favMarketData: favMarketData,
    );
    _redrawFavIfShown();
  }

  @override
  void selectTable(int tableId) {
    selectedTableId = tableId;
    getFavMarketData(tableId);
    update(); // update button selection
  }

  @override
  Future<void> getFavCategory() async {
    final gen = _sessionGeneration;
    printLog('get fav category');
    if (await NetworkUtil.checkInternetConnection()) {
      if (isClosed || gen != _sessionGeneration) return;
      favCatList.clear();
      isGetFavCat = true;
      update();
      final res = await marketFavoritesRepository.getFavTables();
      if (isClosed || gen != _sessionGeneration) return;
      printLog(res?.data);
      if (res?.success == true) {
        printLog('res::: ${res?.data}');
        List<FavouriteModel>? result = res?.data;
        isGetFavCat = false;
        favCatList.assignAll(result ?? const []);
        // No tables yet: show the empty state (first threw, so the loader
        // never stopped).
        if (favCatList.isNotEmpty) {
          final firstId = favCatList.first.id;
          if (firstId != null) {
            selectedTableId = firstId;
            getFavMarketData(firstId);
          }
        }
        update();
        for (var item in favCatList) {
          printLog(item.toJson());
        }
      } else {
        isGetFavCat = false;
        update();
      }
    } else {
      if (isClosed || gen != _sessionGeneration) return;
      NetworkUtil.networkErrorMessage();
      isGetFavCat = false;
      update();
    }
  }

  void updateFavViewMode(String mode) {
    favCurrentViewMode = mode;
    update(); // UI রিবিল্ড করার জন্য
  }
}
