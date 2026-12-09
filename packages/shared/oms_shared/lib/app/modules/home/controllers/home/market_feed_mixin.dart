part of '../home_controller.dart';

/// Market list feed for market_widget: ticks, marquee, sectors, distribution.
mixin MarketFeedMixin on HomeState {
  List<String> get filtersSectorList => _marketSectorFilterStore.sectors;

  @override
  void _handleMarketMessage(dynamic message) async {
    final MarketTickMessage event;
    try {
      event = MarketTickMessage.decode(message.toString());
    } on Exception catch (e) {
      debugLog(() => 'Error processing market message: $e');
      return;
    }
    try {
      final jsonResponse = event.payload;
      // Handle different message types
      if (event.kind == MarketTickKind.session) {
        currentSession.value = jsonResponse['cs'];
        update(['marketSession']);
      } else if (event.kind == MarketTickKind.heartbeat) {
        // Handle heartbeat
      } else if (event.kind == MarketTickKind.marketIndex) {
        // Handle index data
      } else if (event.kind == MarketTickKind.quote) {
        _processMarketData(jsonResponse);
      }
      // Update sector filters
      _updateSectorFilters(jsonResponse);
    } on Exception catch (e) {
      debugLog(() => 'Error processing market message: $e');
    }
    // Top Stocks uses the same feed; it used to open a second socket for it.
    // Kept separate so a failure there can never affect the home screen.
    try {
      marketService.onMarketPayload(event.payload);
    } catch (e) {
      debugLog(() => 'Error in Top Stocks feed: $e');
    }
  }

  void _processMarketData(Map<String, dynamic> jsonResponse) {
    final incoming = _marketTickStore.apply(jsonResponse);

    if (incoming == null || incoming.orderBook == null) return;

    _updateMarqueeIncremental(incoming);

    final now = DateTime.now();
    bool isFirstTime = !_firstDataLoaded && marketList.isEmpty;

    // --- Helper 1: List Update Function ---
    void flushListDataToUI() {
      if (isClosed) return;

      final latestValues = _marketTickStore.quotes.toList();
      marketList.assignAll(latestValues);
      marketListAll.assignAll(latestValues);

      if (!_firstDataLoaded && marketList.isNotEmpty) {
        _firstDataLoaded = true;
        _finalizeInitialData();
      }
      _selectQuoteAfterExchangeSwitch();
      _rebuildFavAfterExchangeSwitch();

      if (ExchangeService.currentFor(ExchangeScope.portfolio) ==
              StockExchange.dse &&
          Get.isRegistered<PositionController>()) {
        Get.find<PositionController>().update();
      }

      if (Get.isRegistered<WatchListController>()) {
        if (currentIndex == 2 || isFirstTime) {
          _watchlistDirty = false;
          Get.find<WatchListController>().applyFilters();
        } else {
          _watchlistDirty = true;
        }
      }
      if (ExchangeService.currentFor(ExchangeScope.search) ==
              StockExchange.dse &&
          Get.isRegistered<GlobalSearchController>()) {
        Get.find<GlobalSearchController>().syncLiveData();
      }

      // Keep the selected Details/Trade stock live on DSE ticks so LTP, Vol,
      // High/Low, and circuit limits do not freeze at the initial snapshot.
      var selectedUpdated = false;
      final selectedOrderBook = marketData.orderBook;
      if (selectedOrderBook != null && !CseMarketService.isShown) {
        final latestSelected = _marketTickStore.quoteFor(selectedOrderBook);
        if (latestSelected != null && !identical(latestSelected, marketData)) {
          marketData = latestSelected;
          selectedUpdated = true;
        }
      }

      update([
        'marketList',
        'indexList',
        'marquee',
        if (selectedUpdated) 'trade_ticker_data',
      ]);
    }

    // ২. Medium Track (Throttling 500ms): লিস্ট আপডেট
    if (isFirstTime ||
        now.difference(_lastListUpdateTime).inMilliseconds > 500) {
      _marketUpdateTimer?.cancel();
      flushListDataToUI();
      _lastListUpdateTime = now;
    } else if (_marketUpdateTimer?.isActive != true) {
      // One pending trailing flush is enough: it reads the tick store when it
      // fires, so re-creating the timer on every tick added nothing.
      _marketUpdateTimer = Timer(const Duration(milliseconds: 500), () {
        flushListDataToUI();
        if (currentIndex == 0 || _refreshSectorSummaryAfterSwitch) {
          _runHeavyMarketCalculations();
        } else {
          _heavyAnalyticsDirty = true;
        }
      });
    }

    // ৩. Slow Track (Throttling 2000ms): হেভি ক্যালকুলেশন (only while Market
    // tab is active or on initial/exchange-switch refresh; otherwise deferred
    // until the user returns to Market).
    if (isFirstTime ||
        _refreshSectorSummaryAfterSwitch ||
        (currentIndex == 0 &&
            now.difference(_lastHeavyTaskTime).inMilliseconds > 2000)) {
      _runHeavyMarketCalculations();
      _lastHeavyTaskTime = now;
    } else if (currentIndex != 0) {
      _heavyAnalyticsDirty = true;
    }
  }

  void _runHeavyMarketCalculations() {
    if (isClosed || marketListAll.isEmpty) return;
    _heavyAnalyticsDirty = false;

    Future.microtask(() {
      if (isClosed || marketListAll.isEmpty) return;
      chartData = _marketSnapshotAnalytics.calculateSectorGainers(
        marketListAll,
      );
      chartDataShareType = _marketSnapshotAnalytics
          .calculateSectorShareTypeValues(marketListAll);

      _calculateDistributionCounts(marketListAll);
      sectorSummaryList = generateSectorSummary(marketListAll);

      update([
        'marketListByGainer',
        'marketListByShareType',
        'sectorListUpdate',
        'distributionChartUpdate',
      ]);
      if (_refreshSectorSummaryAfterSwitch && sectorSummaryList.isNotEmpty) {
        _refreshSectorSummaryAfterSwitch = false;
        update(['sectorSummary']);
      }
    });
  }

  @override
  void _flushPendingTabWork() {
    if (isClosed) return;
    if (currentIndex == 0) {
      if (_heavyAnalyticsDirty) {
        _runHeavyMarketCalculations();
        _lastHeavyTaskTime = DateTime.now();
      }
      if (CseMarketService.isShownFor(ExchangeScope.market)) {
        Get.find<CseMarketService>().refreshMarketAnalyticsIfNeeded();
      }
    } else if (currentIndex == 2 && _watchlistDirty) {
      _watchlistDirty = false;
      if (Get.isRegistered<WatchListController>()) {
        Get.find<WatchListController>().applyFilters();
      }
    }
  }

  // ==========================================================
  // ১. Gainer (Up/Down/Equal) চার্ট ডেটা জেনারেটর
  // ==========================================================

  // ==========================================================
  // ২. Share Type (Category) চার্ট ডেটা জেনারেটর
  // ==========================================================

  //  Sector Summary Generator Function (With Filter Condition)
  List<SectorDataModel> generateSectorSummary(List<MarketModel> allItems) =>
      _sectorSummaryAggregator.generate(allItems);

  //  নতুন ক্যালকুলেশন ফাংশন
  void _calculateDistributionCounts(List<MarketModel> list) {
    final summary = _marketSnapshotAnalytics.calculateMovementDistribution(
      list,
      buckets,
    );
    if (summary == null) return;
    distributionCounts = summary.counts;
    distributionTotal = summary.total;
    distributionMaxCount = summary.maxCount;
  }

  // =================================================================================
  // =================================================================================

  List<MarketModel> getRelatedAssets(
    MarketModel selectedItem,
    List<MarketModel> allItems,
  ) {
    if (selectedItem.sector == null || selectedItem.sector!.isEmpty) return [];

    final Set<String> seenShortNames = {}; //  ডুপ্লিকেট ট্র্যাক করার জন্য Set
    final List<MarketModel> uniqueRelatedList = [];

    for (var item in allItems) {
      // ১. একই সেক্টর হতে হবে
      bool isSameSector = item.sector == selectedItem.sector;

      // ২. একই ইন্সট্রুমেন্ট টাইপ হতে হবে
      bool isSameType = item.instrumentType == selectedItem.instrumentType;

      // ৩. নিজে নিজেকে যেন সাজেস্ট না করে
      bool isNotSelf = item.shortName != selectedItem.shortName;

      if (isSameSector && isSameType && isNotSelf) {
        //  ৪. ডুপ্লিকেট চেক: যদি shortName আগে থেকে Set-এ না থাকে, তবেই লিস্টে অ্যাড হবে
        if (item.shortName != null &&
            !seenShortNames.contains(item.shortName)) {
          seenShortNames.add(item.shortName!); // Set-এ নাম সেভ করে রাখা হলো
          uniqueRelatedList.add(item);
        }
      }
    }

    //  ৫. সবচেয়ে অ্যাক্টিভ রিলেটেড স্টকগুলো আগে দেখানোর জন্য ভলিউম অনুযায়ী সর্ট করা
    uniqueRelatedList.sort((a, b) => (b.volume ?? 0).compareTo(a.volume ?? 0));

    // টপ ১০টি ইউনিক রিলেটেড স্টক রিটার্ন করা
    return uniqueRelatedList.take(10).toList();
  }

  // call this after you update _marketMap and marketList
  void _updateMarqueeIncremental(MarketModel incoming) {
    if (incoming.group != "PUBLIC") return;
    final holder = MarqueeHolder(
      status: incoming.status,
      shortName: incoming.shortName,
      chg: incoming.chg,
      last: incoming.last,
      d: incoming.d,
    );
    // marqueeList is kept sorted by shortName, so the marquee can index it
    // directly instead of copying and sorting it for every item it builds,
    // and a tick finds its row by binary search instead of a full scan.
    final key = holder.shortName ?? '';
    var lo = 0, hi = marqueeList.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if ((marqueeList[mid].shortName ?? '').compareTo(key) < 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    for (
      var i = lo;
      i < marqueeList.length && (marqueeList[i].shortName ?? '') == key;
      i++
    ) {
      if (marqueeList[i].shortName == holder.shortName) {
        marqueeList[i] = holder;
        return;
      }
    }
    marqueeList.insert(lo, holder);
  }

  // Share Type (Category) চার্টের ডেটা

  // সরাসরি marketList থেকে Share Type ডেটা জেনারেট করার ফাংশন

  void _updateSectorFilters(Map<String, dynamic> jsonResponse) {
    // Same field MarketModel.fromJson reads, without building a whole model.
    if (_marketSectorFilterStore.addSector(jsonResponse['sc'] as String?)) {
      update(['sectorFilters']);
    }
  }

  void _finalizeInitialData() {
    isMarket = false;
    update(['marketList']);
    update();
    printLog('Market data initialized with ${marketList.length} items');
  }

  @override
  void _resetMarketState() {
    _firstDataLoaded = false;
    marketList.clear();
    _marketTickStore.clear();
    isMarket = true;
    update(['marketList', 'marquee']);
  }

  @override
  void _initializeFilters() {
    _marketSectorFilterStore.reset();
  }

  // ================= index socket ========================

  // sector summary map
  Map<String, Map<String, int>> get sectorSummary =>
      _marketStatistics.sectorSummary;
}
