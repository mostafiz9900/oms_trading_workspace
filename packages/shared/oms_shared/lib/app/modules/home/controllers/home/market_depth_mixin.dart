part of '../home_controller.dart';

/// Market depth for the trade screen depth panel.
mixin MarketDepthMixin on HomeState {
  // https://bnpnama.info/
  @override
  void _handleMarketDepthMessage(String message) {
    try {
      final jsonResponse = jsonDecode(message);

      if (jsonResponse is Map<String, dynamic>) {
        if (jsonResponse.containsKey('message')) {
          debugLog(() => '✅ Connected Market Depth: ${jsonResponse['message']}');
          return;
        }
        if (jsonResponse['type'] == 'heartbeat') return;

        jsonResponse.forEach((key, value) {
          if (value is Map<String, dynamic>) {
            try {
              final depth = MarketDepthData.fromJson(value);
              buys = depth.buy; // Removed ?? [] as the model already handles it
              sells = depth.sell;
            } catch (e) {
              debugLog(() => '❌ Error parsing depth key $key: $e');
            }
          }
        });
        refreshMarketDepth();
      }
    } catch (e) {
      debugLog(() => '❌ Error parsing market depth data: $e');
    }
  }

  /// Throttled redraw of the depth panel for live depth ticks (DSE and CSE).
  /// buys/sells are already updated, so the trailing run draws the latest.
  void refreshMarketDepth() => _marketDepthThrottle.run(() {
    if (isClosed) return;
    syncAutoLimitPriceOnFirstDepth();
    update(['market_depth']);
    // A market BUY's order value follows the best buy price.
    if (autoOrderPrice != null) calculateTotal();
  });

  void toggleMarketDepth() {
    isMarketDepthExpanded = !isMarketDepthExpanded;
    update(["market_depth"]);
  }

  // Message send: to the depth feed of the shown exchange (CSE has its own
  // socket in CseMarketService; DSE as before).
  @override
  void _sendMarketDepthPayload(String type, MarketIdentifier orderbookId) {
    if (CseMarketService.isShown) {
      Get.find<CseMarketService>().sendDepth(type, orderbookId);
      return;
    }
    _sendDseDepthPayload(type, orderbookId);
  }

  @override
  void _sendDseDepthPayload(String type, MarketIdentifier orderbookId) {
    final payload = {"type": type, "ob": orderbookId}; //ob orderbook
    //change for new
    debugLog(() => 'SendPayload :: $payload');
    _webSocketService.sendMessage(
      AppConfig.marketDepthSocketId,
      jsonEncode(payload),
    );
  }

  @override
  Future<void> manageMarketDepth(
    MarketIdentifier newOrderBookId, {
    MarketModel? selectedMarket,
  }) async {
    printLog('newOrderBookId:: $newOrderBookId');
    if (newOrderBookId == 0) {
      await markerInfo();
      return;
    }
    final MarketIdentifier oldOrderBookId =
        await StorageService.read(_selectedOrderBookKey) ?? 0;
    printLog('old order book id:: $oldOrderBookId');
    if (oldOrderBookId != newOrderBookId) {
      // New stock: clear stale depth so the previous stock's bid/ask never
      // leaks into the new stock's initial price or depth panel.
      if (!CseMarketService.isShown) {
        buys = [];
        sells = [];
      }
      _marketDepthThrottle.clear();
      _sendMarketDepthPayload(AppConstants.unsubscribe, oldOrderBookId);
      _sendMarketDepthPayload(AppConstants.subscribe, newOrderBookId);
      await StorageService.save(_selectedOrderBookKey, newOrderBookId);
      await markerInfo(selectedMarket: selectedMarket);
    } else {
      _sendMarketDepthPayload(AppConstants.subscribe, newOrderBookId);
      await markerInfo(selectedMarket: selectedMarket);
    }
  }
}
