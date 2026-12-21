part of '../home_controller.dart';

/// Selected instrument for quote_widget: company, dividend, EPS, chart.
mixin QuoteMixin on HomeState {
  String _historyTicker(MarketModel market) {
    final fln = market.filterName?.trim();
    if (fln != null && fln.isNotEmpty) return fln;
    return market.shortName?.trim() ?? '';
  }

  @override
  void _syncHistoricalVolume(MarketModel market) {
    final orderBook = market.orderBook;
    if (orderBook == null || !Get.isRegistered<HistoricalVolumeController>()) {
      return;
    }
    final ticker = _historyTicker(market);
    if (ticker.isEmpty) return;
    Get.find<HistoricalVolumeController>().ensureLoadedFor(ticker, orderBook);
  }

  static const String detailedStatsViewUpdateId = 'quote_stats_view';
  static const String _detailedStatsCardViewKey =
      'quote_detailed_stats_card_view';

  /// False = classic compact stats grid (default); true = StockNow-style
  /// grouped cards. Persisted in local storage across sessions.
  bool get isDetailedStatsCardView =>
      StorageService.readSync<bool>(_detailedStatsCardViewKey) ?? false;

  void toggleDetailedStatsView() {
    StorageService.save(_detailedStatsCardViewKey, !isDetailedStatsCardView);
    update([detailedStatsViewUpdateId]);
  }

  void changeTabQuote(int index) {
    currentTabIndexQuote = index;
    loadTabData(index);
    if (currentTabIndexQuote == 3) {
      _syncHistoricalVolume(marketData);
    }
    update(['quote_tab']);
  }

  void changeShortName(String name) {
    shortName = name;
    update();
    printLog('shortName: $shortName');
    String input = "Hello World! Welcome to Flutter.";
    String firstWord = getFirstWord(input);
    printLog(firstWord);
  }

  String getFirstWord(String text) {
    if (text.isEmpty) {
      return '';
    }
    List<String> words = text.split(' ');
    return words.isNotEmpty ? words[0] : '';
  }

  int _companyLoadSeq = 0;

  Future<void> loadCompany(String symbol) async {
    final clean = symbol.trim();
    if (clean.isEmpty || clean.toLowerCase() == 'null') return;
    final upper = clean.toUpperCase();
    final seq = ++_companyLoadSeq;
    printLog('model.shortName: == $clean');
    if (company?.symbol?.toUpperCase() != upper) {
      company = null;
    }
    isCompanyLoading = true;
    update(['marketList']);
    try {
      final fetched = await companiesController.getCompanies(upper);
      if (isClosed || seq != _companyLoadSeq) return;
      company = fetched;
      printLog('resul====:${company?.toJson()}');
    } finally {
      if (!isClosed && seq == _companyLoadSeq) {
        isCompanyLoading = false;
        update(['marketList']);
      }
    }
  }

  Future<void> loadDividend(String symbol) async {
    printLog('model.shortName: == $symbol');
    dividendObj = await companiesController.getDividend(symbol.toUpperCase());
    printLog('resul====:${dividendObj?.toMap()}');
    update(['marketList']);
  }

  Future<void> loadEPS(String symbol) async {
    int year = DateTime.now().year;
    epsData = await companiesController.getYearlyEPS(symbol, year);
    update(['marketList']);
  }

  @override
  void loadComanyDividentEPS(String shortName) async {
    await loadCompany(shortName);
    // await loadDividend(shortName);
    // await loadEPS(shortName);
  }

  @override
  Future<void> markerInfo({MarketModel? selectedMarket}) async {
    // An explicit saved/search selection supersedes any pending exchange
    // reselection waiting for the previous venue's feed.
    _quoteInstrumentAfterSwitch = null;
    final MarketIdentifier orderBook =
        selectedMarket?.orderBook ??
        (await StorageService.read(_selectedOrderBookKey) ?? 0);
    final marketList = shownMarket.quotes;

    if (orderBook == 0) {
      _clearSelectedInstrument();
      return;
    }

    // Restore only the saved item for this exchange; never choose index 0 as
    // a fallback when there is no saved or matching selection.
    final selected = selectedMarket?.orderBook == orderBook
        ? selectedMarket
        : marketList.firstWhereOrNull((quote) => quote.orderBook == orderBook);
    if (selected == null) {
      _clearSelectedInstrument();
      return;
    }
    final previousOrderBook = marketData.orderBook;
    final instrumentChanged =
        previousOrderBook != null && previousOrderBook != selected.orderBook;
    marketData = selected;

    if (instrumentChanged) {
      clearOrderQtyFields();
      timeAndSales.clear();
      timeAndSalesHistory.clear();
      newsSingleItem.clear();
    }

    await StorageService.save(_selectedOrderBookKey, marketData.orderBook);
    _sendMarketDepthPayload(AppConstants.subscribe, marketData.orderBook!);
    if ((marketData.shortName ?? '').trim().isNotEmpty) {
      loadComanyDividentEPS(marketData.shortName!);
    }
    _syncHistoricalVolume(marketData);

    update(['marketList', 'trade_ticker_data', 'fav_status']);
    update(['selectedInstrument']);
    update(['trade_root']);
    if (instrumentChanged) {
      update(['timeAndSales', 'timeAndSalesHistory', 'newsSingleItem']);
    }
  }

  void _clearSelectedInstrument() {
    clearOrderQtyFields();
    marketData = MarketModel();
    company = null;
    isCompanyLoading = false;
    dividendObj = null;
    epsData.clear();
    buys.clear();
    sells.clear();
    _marketDepthThrottle.clear();
    timeAndSales.clear();
    timeAndSalesHistory.clear();
    newsSingleItem.clear();
    if (Get.isRegistered<HistoricalVolumeController>()) {
      Get.find<HistoricalVolumeController>().clearData();
    }
    update([
      'marketList',
      'trade_ticker_data',
      'market_depth',
      'timeAndSales',
      'timeAndSalesHistory',
      'newsSingleItem',
    ]);
    update(['trade_root']);
    update(['selectedInstrument']);
  }

  /// Restores a saved item only after it arrives in the selected feed. If
  /// there is no saved item, Details/Trade stay empty for an explicit search.
  @override
  Future<void> restoreSelectedInstrumentIfAvailable() async {
    if (_isPickingAfterSwitch ||
        marketData.orderBook != null ||
        (currentIndex != 1 && currentIndex != 5)) {
      return;
    }
    final epoch = _quoteSelectionEpoch;
    final savedOrderBook = await StorageService.read(_selectedOrderBookKey);
    if (epoch != _quoteSelectionEpoch) return; // the user picked meanwhile
    if (savedOrderBook == null || savedOrderBook == 0) return;
    if (shownMarket.quotes.any((quote) => quote.orderBook == savedOrderBook)) {
      await markerInfo();
    }
  }

  /// Listing shown before a successful Details/Trade exchange switch.
  MarketModel? _quoteInstrumentAfterSwitch;
  bool _isPickingAfterSwitch = false;

  /// Bumped when the user picks a stock for Details/Trade. Background
  /// re-selections (after an exchange switch, restoring the saved stock)
  /// give up if it changed while they waited: they started before the pick
  /// and would otherwise put the previous stock back.
  int _quoteSelectionEpoch = 0;

  /// Details/Trade exchange the last pick was made on, and the last pick
  /// an exchange switch has already accounted for.
  StockExchange? _lastPickExchange;
  int _switchHandledEpoch = 0;

  @override
  void _markExplicitQuoteSelection({StockExchange? targetExchange}) {
    _quoteSelectionEpoch++;
    _quoteInstrumentAfterSwitch = null;
    // Record the target exchange before select() fires any synchronous or
    // asynchronous listener so reloadMarketForExchange() recognizes this pick.
    _lastPickExchange = targetExchange ?? ExchangeService.current;
  }

  /// Called by the exchange-switch listener. True when the switch was made
  /// for a stock the user just picked on the new exchange (search page /
  /// watchlist on another exchange): the listener ran after the pick, so it
  /// must neither clear the pick nor re-select the previous stock.
  @override
  bool _switchIsPartOfPick() {
    final partOfPick =
        _quoteSelectionEpoch != _switchHandledEpoch &&
        _lastPickExchange == ExchangeService.current;
    _switchHandledEpoch = _quoteSelectionEpoch;
    return partOfPick;
  }

  @override
  bool get _quoteReselectPending => _quoteInstrumentAfterSwitch != null;

  /// Lets the favorites page settle after an exchange switch.
  static const exchangeViewStabilityWindow = Duration(seconds: 5);

  /// DSE/CSE switch: drops the old stock's depth and time & sales. The stock
  /// itself stays selected (Trade uses it) until the new feed has it.
  @override
  void _resetQuoteForExchange() {
    FocusManager.instance.primaryFocus?.unfocus();
    final orderBook = marketData.orderBook;
    if (orderBook == null) return;
    // The old stock is on the previous exchange: unsubscribe it there.
    if (!_cseFeedApart) {
      _sendMarketDepthPayload(AppConstants.unsubscribe, orderBook);
    } else if (CseMarketService.isShown) {
      _sendDseDepthPayload(AppConstants.unsubscribe, orderBook);
    } // back on DSE: the CSE depth socket closed with CseMarketService
    _quoteInstrumentAfterSwitch = marketData;
    _clearSelectedInstrument();
  }

  /// Called on feed flushes to reselect the same listing or restore the saved
  /// selection. No unrelated first-row fallback is allowed.
  @override
  Future<void> _selectQuoteAfterExchangeSwitch() async {
    if (_quoteInstrumentAfterSwitch != null) {
      await _pickQuoteAfterSwitch();
    } else {
      await restoreSelectedInstrumentIfAvailable();
    }
  }

  /// The CSE feed (CseMarketService) flushed while shown: what a DSE list
  /// flush does for the stock and favourites after a switch.
  @override
  void onShownFeedFlushed() {
    _selectQuoteAfterExchangeSwitch();
  }

  /// Finds the exact listing in the new exchange. It never picks an unrelated
  /// first item if the same ISIN and board are unavailable.
  Future<void> _pickQuoteAfterSwitch() async {
    final source = _quoteInstrumentAfterSwitch;
    if (source == null || isClosed) return;
    final match =
        MarketListingMatcher.findSameListing(source, _shownStoreQuotes) ??
        MarketListingMatcher.findSameListing(source, shownMarket.quotes);
    if (match == null || match.orderBook == null) return;
    _quoteInstrumentAfterSwitch = null;
    _isPickingAfterSwitch = true;
    final epoch = _quoteSelectionEpoch;
    // Apply the matched listing synchronously so Quote/Trade switch directly
    // to the new exchange's live order book without flashing empty or letting
    // restoreSelectedInstrumentIfAvailable() overwrite it during storage I/O.
    marketData = match;
    update([
      'marketList',
      'trade_ticker_data',
      'fav_status',
      'selectedInstrument',
      'trade_root',
    ]);
    try {
      await StorageService.save(_selectedOrderBookKey, match.orderBook);
      // The user picked a stock while this waited (e.g. a CSE stock from search
      // right after the switch): keep their pick, not the previous stock.
      if (isClosed || epoch != _quoteSelectionEpoch) return;
      await markerInfo(selectedMarket: match);
      if (isClosed || epoch != _quoteSelectionEpoch) return;
      // On Trade, show the new stock's price, as opening Trade does.
      if (currentIndex == 5) {
        setInitialPrice(marketData.activePrice);
        update(['buy_sell_tab']);
      }
      final orderBook = marketData.orderBook;
      if (orderBook != null) {
        subscribeTimeAndSales('tsm', '01', '$orderBook');
        subscribeTimeAndSales('tsb', '02', '$orderBook');
        subscribeTimeAndSales('news_hist', '04', '$orderBook');
      }
    } finally {
      _isPickingAfterSwitch = false;
    }
  }

  @override
  MarketModel getMarketByOrderBookId(
    MarketIdentifier orderBookId, {
    bool isCse = false,
  }) {
    return marketListAll.firstWhere(
      (market) =>
          sameMarketOrderBook(market.orderBook, orderBookId, isCse: isCse),
      orElse: () => MarketModel(),
    );
  }
}
