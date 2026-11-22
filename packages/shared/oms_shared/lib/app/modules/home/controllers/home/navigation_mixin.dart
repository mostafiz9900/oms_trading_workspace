part of '../home_controller.dart';

/// Bottom navigation and tab history for home_view.
mixin HomeNavigationMixin on HomeState {
  @override
  Future<void> loadTabData(int index) async {
    if (index == 0) {
      final MarketIdentifier orderBook =
          await StorageService.read(_selectedOrderBookKey) ?? 0;
      await manageMarketDepth(orderBook);
    } else if (index == 1) {
      subscribeTimeAndSales('tsm', '01', "${marketData.orderBook}");
      subscribeTimeAndSales('tsb', '02', "${marketData.orderBook}");
      subscribeTimeAndSales('news_hist', '04', "${marketData.orderBook}");
    } else if (index == 2 && timeAndSales.isEmpty) {
      subscribeTimeAndSales('tsm', '01', "${marketData.orderBook}");
      subscribeTimeAndSales('tsb', '02', "${marketData.orderBook}");
      subscribeTimeAndSales('news_hist', '04', "${marketData.orderBook}");
    }
  }

  Future<void> reloadHome() async {
    String? deviceId;
    try {
      deviceId = await Helpers.getSecureDeviceId();
    } catch (e) {
      printLog('❌ Could not get deviceId: $e');
      deviceId = null;
    }

    printLog('deviceId :::: $deviceId');

    var isToken = await StorageService.read(StorageConstants.token);

    printLog('isToken home controller::::: $isToken');

    if (isToken != null) {
      timerCont.startTokenCountdown('$isToken');
    }

    // Delay 1 second before loading user info
    Future.delayed(const Duration(seconds: 1), () async {
      if (isToken != null) {
        getUserInfo();
        getFavCategory();
        getFavoriteAllMarketData();
        userBalance();
        await getUserOrder();
      }
    });
  }

  void changeCurrentIndex(int index) async {
    printLog("CurrentIndex before: $currentIndex");
    printLog("Tapped index: $index");

    // Reopening Details while it is empty should take the user straight to
    // stock search, including when Details is already the active tab.
    if (currentIndex == index) {
      if (index == 1 || index == 5) {
        await _openQuoteSearchIfEmpty(targetIndex: index);
      }
      return;
    }

    if (index >= 3) {
      if (await StorageService.read(StorageConstants.token) == null) {
        Helpers.showLoginRequiredDialog();
        return; // এখানেই থেমে যাবে, ইনডেক্স চেঞ্জ হবে না
      }
    }

    tabHistory.remove(
      index,
    ); // যদি আগে থেকেই লিস্টে থাকে, সেটা রিমুভ করবে (যাতে ডুপ্লিকেট না হয়)
    tabHistory.add(index);
    if (index == 0) {
      currentIndex = index;
      update();
      if (marketList.isEmpty) {}
    } else if (index == 1) {
      printLog('change tab index $index');
      currentIndex = index;
      await restoreSelectedInstrumentIfAvailable();
      update();
      await _openQuoteSearchIfEmpty(targetIndex: 1);
    } else if (index == 2) {
      currentIndex = index;
    } else if (index == 3) {
      if (await StorageService.read(StorageConstants.token) == null) {
        Helpers.showLoginRequiredDialog();
      } else {
        currentIndex = index;
        final controller = Get.put(PositionController());
        controller.initializePosition();
      }
    } else if (index == 4) {
      if (await StorageService.read(StorageConstants.token) == null) {
        Helpers.showLoginRequiredDialog();
      } else {
        currentIndex = index;
      }
    } else if (index == 5) {
      if (await StorageService.read(StorageConstants.token) == null) {
        Helpers.showLoginRequiredDialog();
      } else {
        currentIndex = index;
        await restoreSelectedInstrumentIfAvailable();
        tradPriceTextEditField.text = (marketData.activePrice.toStringAsFixed(
          2,
        ));
        update();
        await _openQuoteSearchIfEmpty(targetIndex: 5);
      }
    }
    update();
  }

  Future<void> _openQuoteSearchIfEmpty({required int targetIndex}) async {
    if (marketData.orderBook != null) return;
    final result = await SearchHelper.open();
    if (result?.orderBook == null || result?.shortName == null) return;
    goBottomNabBarPage(targetIndex, result!.orderBook!, selectedMarket: result);
  }

  bool goBack() {
    if (tabHistory.length > 1) {
      // যদি হিস্ট্রিতে ১টির বেশি ট্যাব থাকে, তাহলে বর্তমান ট্যাব রিমুভ করে আগেরটিতে ফিরে যাবে
      tabHistory.removeLast();
      currentIndex = tabHistory.last;
      update();
      return false; // false মানে অ্যাপ থেকে বের হবে না
    } else {
      return true; // true মানে হিস্ট্রি শেষ, এখন অ্যাপ থেকে বের হওয়ার ডায়ালগ দেখাবে
    }
  }

  void changeCurrentIndex2(int index) async {
    previousIndex = currentIndex;

    if (index == 0) {
      currentIndex = index;
      update();
      if (marketList.isEmpty) {}
    } else if (index == 1) {
      printLog('change tab index $index');
      currentIndex = index;
      currentTabIndexQuote = 0;
      await restoreSelectedInstrumentIfAvailable();
      loadTabData(1);
    } else if (index == 2) {
      currentIndex = index;
      update(['marketList']);
    } else if (index == 3) {
      if (await StorageService.read(StorageConstants.token) == null) {
        Helpers.showLoginRequiredDialog();
      } else {
        currentIndex = index;
        if (favCatList.isNotEmpty) {
          selectTable(favCatList.first.id!);
        } else {
          // Show the tab (with its loader) now, not after the network call.
          update();
          await getFavCategory();
          if (favCatList.isNotEmpty) {
            selectTable(favCatList.first.id!);
          }
        }
      }
    } else if (index == 4) {
      if (await StorageService.read(StorageConstants.token) == null) {
        Helpers.showLoginRequiredDialog();
      } else {
        currentIndex = index;
        final controller = Get.put(PositionController());
        controller.initializePosition();
      }
    } else if (index == 5) {
      if (await StorageService.read(StorageConstants.token) == null) {
        Helpers.showLoginRequiredDialog();
      } else {
        currentIndex = index;
        await restoreSelectedInstrumentIfAvailable();
        tradPriceTextEditField.text = (marketData.activePrice.toStringAsFixed(
          2,
        ));
      }
    }
    printLog("previseIndex index: $previousIndex");
    printLog("CurrentIndex before: $currentIndex");
    printLog("Tapped index: $index");

    update();
  }

  @override
  void goBottomNabBarPage(
    int index,
    MarketIdentifier orderBookId, {
    ExchangeScope sourceScope = ExchangeScope.quoteTrade,
    MarketModel? selectedMarket,
  }) async {
    printLog('index nab bar :: $index');
    if ((index == 1 || index == 5) &&
        sourceScope != ExchangeScope.quoteTrade &&
        Get.isRegistered<ExchangeService>()) {
      final exchange = Get.find<ExchangeService>();
      exchange.select(
        exchange.exchangeFor(sourceScope),
        scope: ExchangeScope.quoteTrade,
      );
    }
    // An explicit pick: any background re-selection of the previous stock
    // (started by an exchange switch just now) must not override it.
    if (index == 1 || index == 5) _markExplicitQuoteSelection();
    previousIndex = currentIndex;

    try {
      if (index == 0) {
        printLog('change tab index $index');
        currentIndex = index;
      } else if (index == 1) {
        currentIndex = index;
        currentTabIndexQuote = 0;
        update();
        printLog('orderBookId:: $orderBookId');
        await manageMarketDepth(orderBookId, selectedMarket: selectedMarket);
        _subscribeQuoteFeeds(orderBookId);
      } else if (index == 2) {
        printLog('change tab index $index');
        currentIndex = index;
      } else if (index == 3) {
        printLog('change tab index $index');
        if (await StorageService.read(StorageConstants.token) == null) {
          Helpers.showLoginRequiredDialog();
        } else {
          currentIndex = index;
        }
      } else if (index == 4) {
        if (await StorageService.read(StorageConstants.token) == null) {
          Helpers.showLoginRequiredDialog();
        } else {
          currentIndex = index;
          printLog('change tab index=== $currentIndex');
          await manageMarketDepth(orderBookId);
          loadComanyDividentEPS('${marketData.shortName}');
          update();
        }
      } else if (index == 5) {
        if (await StorageService.read(StorageConstants.token) == null) {
          Helpers.showLoginRequiredDialog();
        } else {
          currentIndex = index;
          // The picked stock itself: the feed list can be empty for a moment
          // (market socket refresh), which left Trade on the old stock.
          await manageMarketDepth(orderBookId, selectedMarket: selectedMarket);
          // Details shares this stock: load its time & sales and news too, so
          // Details is not left on the previous stock's tape.
          _subscribeQuoteFeeds(orderBookId);
          printLog('change tab index=== $currentIndex');
          update();
        }
      }
    } catch (error) {
      printLog('og bottom nab $error');
    }
    printLog('currentIndex :: $currentIndex');
    update();
  }

  /// Time & sales, trade history and news of the stock Details/Trade show.
  void _subscribeQuoteFeeds(MarketIdentifier orderBookId) {
    subscribeTimeAndSales("tsm", "01", "$orderBookId");
    subscribeTimeAndSales("tsb", "02", "$orderBookId");
    subscribeTimeAndSales("news_hist", "04", "$orderBookId");
  }
}
