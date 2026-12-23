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
      final ob = marketData.orderBook;
      if (ob == null || (ob is String && ob.trim().isEmpty)) return;
      subscribeTimeAndSales('tsm', '01', '$ob');
      subscribeTimeAndSales('tsb', '02', '$ob');
      subscribeTimeAndSales('news_hist', '04', '$ob');
    } else if (index == 2 &&
        shownMarket.timeAndSales.isEmpty &&
        shownMarket.timeAndSalesHistory.isEmpty &&
        shownMarket.newsSingleItem.isEmpty) {
      final ob = marketData.orderBook;
      if (ob == null || (ob is String && ob.trim().isEmpty)) return;
      subscribeTimeAndSales('tsm', '01', '$ob');
      subscribeTimeAndSales('tsb', '02', '$ob');
      subscribeTimeAndSales('news_hist', '04', '$ob');
    }
  }

  Future<void> reloadHome() async {
    final gen = _sessionGeneration;
    String? deviceId;
    try {
      deviceId = await Helpers.getSecureDeviceId();
    } catch (e) {
      printLog('❌ Could not get deviceId: $e');
      deviceId = null;
    }

    printLog('deviceId :::: $deviceId');

    var isToken = await StorageService.read(StorageConstants.token);
    if (isClosed || gen != _sessionGeneration) return;

    if (isToken != null) {
      // Load userInfo synchronously right away so Drawer, Portfolio, Position,
      // and Trade never read an empty UserProfile during the first second.
      getUserInfo();
      timerCont.startTokenCountdown('$isToken');
    }

    // Delay 1 second before fetching user network feeds
    Future.delayed(const Duration(seconds: 1), () async {
      if (isClosed || gen != _sessionGeneration) return;
      final currentToken = await StorageService.read(StorageConstants.token);
      if (isClosed || gen != _sessionGeneration || currentToken == null) return;
      getUserInfo();
      getFavCategory();
      getFavoriteAllMarketData();
      userBalance();
      await getUserOrder();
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

    FocusManager.instance.primaryFocus?.unfocus();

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
      _flushPendingTabWork();
      update();
      if (marketList.isEmpty) {}
    } else if (index == 1) {
      printLog('change tab index $index');
      currentIndex = index;
      await restoreSelectedInstrumentIfAvailable();
      if (marketData.orderBook != null && shownMarket.timeAndSales.isEmpty) {
        _subscribeQuoteFeeds(marketData.orderBook!);
      }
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
        _ensurePositionsInitialized();
        await restoreSelectedInstrumentIfAvailable();
        setInitialPrice(marketData.activePrice);
        update();
        await _openQuoteSearchIfEmpty(targetIndex: 5);
      }
    }
    _flushPendingTabWork();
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
      FocusManager.instance.primaryFocus?.unfocus();
      // যদি হিস্ট্রিতে ১টির বেশি ট্যাব থাকে, তাহলে বর্তমান ট্যাব রিমুভ করে আগেরটিতে ফিরে যাবে
      tabHistory.removeLast();
      currentIndex = tabHistory.last;
      _flushPendingTabWork();
      update();
      return false; // false মানে অ্যাপ থেকে বের হবে না
    } else {
      return true; // true মানে হিস্ট্রি শেষ, এখন অ্যাপ থেকে বের হওয়ার ডায়ালগ দেখাবে
    }
  }

  void changeCurrentIndex2(int index) async {
    FocusManager.instance.primaryFocus?.unfocus();
    previousIndex = currentIndex;

    if (index == 0) {
      currentIndex = index;
      _flushPendingTabWork();
      update();
      if (marketList.isEmpty) {}
    } else if (index == 1) {
      printLog('change tab index $index');
      currentIndex = index;
      currentTabIndexQuote = 0;
      update(['quote_tab']);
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
        _ensurePositionsInitialized();
        await restoreSelectedInstrumentIfAvailable();
        setInitialPrice(marketData.activePrice);
      }
    }
    printLog("previseIndex index: $previousIndex");
    printLog("CurrentIndex before: $currentIndex");
    printLog("Tapped index: $index");

    _flushPendingTabWork();
    update();
  }

  @override
  void goBottomNabBarPage(
    int index,
    MarketIdentifier orderBookId, {
    ExchangeScope sourceScope = ExchangeScope.quoteTrade,
    MarketModel? selectedMarket,
    StockExchange? targetExchange,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    printLog('index nab bar :: $index');
    previousIndex = currentIndex;

    try {
      if (index == 1 || index == 5) {
        final hasExchangeService = Get.isRegistered<ExchangeService>();
        // An explicit [targetExchange] (the stock's own exchange) wins over
        // the exchange selected on the source page.
        final exchange =
            targetExchange ??
            (sourceScope != ExchangeScope.quoteTrade && hasExchangeService
                ? Get.find<ExchangeService>().exchangeFor(sourceScope)
                : ExchangeService.current);
        // Mark the explicit pick BEFORE select() so a synchronous exchange
        // worker never clears the tapped stock or queues the previous stock.
        _markExplicitQuoteSelection(targetExchange: exchange);
        if ((targetExchange != null ||
                sourceScope != ExchangeScope.quoteTrade) &&
            hasExchangeService) {
          Get.find<ExchangeService>().select(
            exchange,
            scope: ExchangeScope.quoteTrade,
          );
        }
      }

      if (index == 0) {
        printLog('change tab index $index');
        currentIndex = index;
      } else if (index == 1) {
        currentIndex = index;
        currentTabIndexQuote = 0;
        tabHistory.remove(index);
        tabHistory.add(index);
        update(['quote_tab']);
        if (selectedMarket != null && selectedMarket.orderBook == orderBookId) {
          final instrumentChanged =
              marketData.orderBook != selectedMarket.orderBook;
          if (instrumentChanged) {
            clearOrderQtyFields();
            company = null;
            isCompanyLoading = (selectedMarket.shortName ?? '')
                .trim()
                .isNotEmpty;
            timeAndSales.clear();
            timeAndSalesHistory.clear();
            newsSingleItem.clear();
          }
          marketData = selectedMarket;
          if (instrumentChanged) {
            _syncHistoricalVolume(selectedMarket);
          }
          update([
            'selectedInstrument',
            'marketList',
            'trade_ticker_data',
            'trade_root',
            if (instrumentChanged) ...[
              'timeAndSales',
              'timeAndSalesHistory',
              'newsSingleItem',
            ],
          ]);
        }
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
          _ensurePositionsInitialized();
          tabHistory.remove(index);
          tabHistory.add(index);
          if (selectedMarket != null &&
              selectedMarket.orderBook == orderBookId) {
            final instrumentChanged =
                marketData.orderBook != selectedMarket.orderBook;
            if (instrumentChanged) {
              clearOrderQtyFields();
              if (!CseMarketService.isShown) {
                buys = [];
                sells = [];
              }
              company = null;
              isCompanyLoading = (selectedMarket.shortName ?? '')
                  .trim()
                  .isNotEmpty;
              timeAndSales.clear();
              timeAndSalesHistory.clear();
              newsSingleItem.clear();
            }
            marketData = selectedMarket;
            if (instrumentChanged) {
              _syncHistoricalVolume(selectedMarket);
            }
            setInitialPrice(selectedMarket.activePrice);
            update([
              'selectedInstrument',
              'marketList',
              'trade_ticker_data',
              'trade_root',
              'buy_sell_tab',
              if (instrumentChanged) ...[
                'timeAndSales',
                'timeAndSalesHistory',
                'newsSingleItem',
              ],
            ]);
          }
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
    _flushPendingTabWork();
    update();
  }

  /// Ensures live holdings are loaded when entering Trade directly (before
  /// the user has visited the Portfolio tab).
  void _ensurePositionsInitialized() {
    if (!Get.isRegistered<WebSocketService>()) return;
    final controller = Get.isRegistered<PositionController>()
        ? Get.find<PositionController>()
        : Get.put(PositionController());
    if (!controller.isInitialized) {
      controller.initializePosition();
    }
  }

  /// Time & sales, trade history and news of the stock Details/Trade show.
  void _subscribeQuoteFeeds(MarketIdentifier orderBookId) {
    subscribeTimeAndSales("tsm", "01", "$orderBookId");
    subscribeTimeAndSales("tsb", "02", "$orderBookId");
    subscribeTimeAndSales("news_hist", "04", "$orderBookId");
  }
}
