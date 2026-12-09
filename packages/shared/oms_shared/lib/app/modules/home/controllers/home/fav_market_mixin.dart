part of '../home_controller.dart';

/// Favourite lists for fav_market_view.
mixin FavMarketMixin on HomeState {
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

  Future<void> addMarketDataToFav(AddFavItemRequest requestData) async {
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
        Get.back();
        Helpers.snackBarForSuccess2(bodyText: '${res?.data}');
        getFavoriteAllMarketData();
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
    if (await NetworkUtil.checkInternetConnection()) {
      final seq = ++_favTableLoadSeq;
      loadingFav = true;
      update();
      final res = await marketFavoritesRepository.favMarketData(tableId);
      if (isClosed || seq != _favTableLoadSeq) return;
      printLog(res?.success);
      if (res?.success == true) {
        favMarketData = res!.data!;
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
      NetworkUtil.networkErrorMessage();
      loadingFav = false;
      update();
    }
  }

  @override
  Future<void> getFavoriteAllMarketData() async {
    if (await NetworkUtil.checkInternetConnection()) {
      final res = await marketFavoritesRepository.favoriteAllMarketData();
      if (res?.success == true) {
        favAllMarketData = res!.data!;
        update();
        // Watch List rows show the heart from isFav(); that page redraws
        // through its own controller, not through a bare update().
        if (Get.isRegistered<WatchListController>()) {
          Get.find<WatchListController>().update(['watchListUI']);
        }
      }
    } else {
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

  Future<void> unfavoriteMarketData(int favId) async {
    if (await NetworkUtil.checkInternetConnection()) {
      loadingFav = true;
      update();
      final res = await marketFavoritesRepository.unfavoriteMarketData(favId);
      printLog(res?.success);
      if (res?.success == true) {
        loadingFav = false;
        update();
        Get.back();
        getFavMarketData(selectedTableId);
        getFavoriteAllMarketData();
        Helpers.snackBarForSuccess2(bodyText: '${res?.data}');
      } else {
        Get.back();
        Helpers.snackbarForErorr2(bodyText: '${res?.errorMessage}');
        printLog('get Fav Market Data error :: ${res?.errorMessage}');
        loadingFav = false;
        update();
      }
    } else {
      NetworkUtil.networkErrorMessage();
      loadingFav = false;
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

  void onFavoritesExchangeChanged() {
    favMarketParseList = [];
    _favRebuildWindow?.cancel();
    _favRebuildWindow = Timer(QuoteMixin.exchangeViewStabilityWindow, () {});
    _rebuildFavAfterExchangeSwitch();
    _redrawFavIfShown();
  }

  void onFavoritesFeedFlushed() {
    if (_favRebuildWindow?.isActive != true) return;
    favMarketParseList = parseFavMarketList(
      marketList: favoritesFeed.quotes,
      favMarketData: favMarketData,
    );
    _redrawFavIfShown();
  }

  /// Favourites tab index in HomeView.
  static const _favTab = 3;

  /// A bare update() rebuilds HomeView with all six tabs (~100 ms on a low-end
  /// phone), so the DSE/CSE switch redraws Favourites only while it is open;
  /// opening the tab reloads it (selectTable) anyway.
  void _redrawFavIfShown() {
    if (currentIndex == _favTab) update();
  }

  @override
  void _rebuildFavAfterExchangeSwitch() {
    if (_favRebuildWindow?.isActive != true) return;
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
    printLog('get fav category');
    if (await NetworkUtil.checkInternetConnection()) {
      favCatList.clear();
      isGetFavCat = true;
      update();
      final res = await marketFavoritesRepository.getFavTables();
      printLog(res?.data);
      if (res?.success == true) {
        printLog('res::: ${res?.data}');
        List<FavouriteModel>? result = res?.data;
        isGetFavCat = false;
        favCatList.assignAll(result ?? const []);
        // No tables yet: show the empty state (first threw, so the loader
        // never stopped).
        if (favCatList.isNotEmpty) {
          selectedTableId = favCatList.first.id!;
          getFavMarketData(favCatList.first.id!);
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
