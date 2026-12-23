part of '../home_controller.dart';

/// Order entry for trade_widget: order type, price, quantity, submit.
mixin TradeMixin on HomeState {
  static const int maxOrderQty = 999999999;

  void setBuySellActive(SideType2 value) {
    final sideChanged = buySellTabActive != value;
    buySellTabActive = value;
    if (sideChanged &&
        !_userEditedTradePrice &&
        isLimitOrderType(selectOrderType)) {
      _applySideLimitPrice(value);
    }
    update(['buy_sell_tab']);
    // Order value depends on the side (see [autoOrderPrice]).
    calculateTotal();
  }

  void changeOrderType(String data) {
    selectOrderType = data;
    if (isLimitOrderType(data) && !_userEditedTradePrice) {
      _applySideLimitPrice(buySellTabActive);
    }
    update(['trade_dropdowns']);
    // Order value depends on the order type (see [autoOrderPrice]).
    calculateTotal();
  }

  static bool isLimitOrderType(String? orderType) {
    final trimmed = (orderType ?? '').trim();
    return trimmed.isEmpty || trimmed.toUpperCase() == 'LIMIT';
  }

  static bool isMarketOrderType(String? orderType) =>
      (orderType ?? '').trim().toUpperCase() == 'MARKET';

  static bool isMarketAtBestOrderType(String? orderType) {
    final upper = (orderType ?? '').trim().toUpperCase();
    return upper == 'MARKET AT BEST' || upper == 'MARKET_AT_BEST';
  }

  /// Maps UI order type labels (`Limit`, `Market`, `Market At Best`) to the
  /// exact OMS wire values used by the web trader (`LIMIT`, `MARKET`,
  /// `MARKET_AT_BEST`).
  static String? orderTypePayloadValue(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final upper = trimmed.toUpperCase();
    if (upper == 'LIMIT') return 'LIMIT';
    if (upper == 'MARKET') return 'MARKET';
    if (upper == 'MARKET AT BEST' || upper == 'MARKET_AT_BEST') {
      return 'MARKET_AT_BEST';
    }
    return upper.replaceAll(RegExp(r'\s+'), '_');
  }

  /// Maps UI Validity labels (or raw codes) to the exact FIX `timeInForce`
  /// codes used by the web trader (`Day→0`, `FOK→4`, `IOC→3`, `Session→S`,
  /// `GTC→1`, `GTD→6`). Defaults to `'0'` (Day).
  static String timeInForcePayloadValue(String? raw) {
    final upper = (raw ?? '').trim().toUpperCase();
    switch (upper) {
      case '0':
      case 'DAY':
        return '0';
      case '4':
      case 'FOK':
      case 'FILL_OR_KILL':
        return '4';
      case '3':
      case 'IOC':
      case 'IMMEDIATE_OR_CANCEL':
        return '3';
      case 'S':
      case 'SESSION':
        return 'S';
      case '1':
      case 'GTC':
      case 'GOOD_TILL_CANCEL':
        return '1';
      case '6':
      case 'GTD':
      case 'GOOD_TILL_DATE':
        return '6';
      default:
        return '0';
    }
  }

  /// Maps backend `timeInForce` code or name back to the UI Validity label.
  static String? timeInForceLabelFromValue(String? raw) {
    final upper = (raw ?? '').trim().toUpperCase();
    switch (upper) {
      case '0':
      case 'DAY':
        return 'Day';
      case '4':
      case 'FOK':
      case 'FILL_OR_KILL':
        return 'FOK';
      case '3':
      case 'IOC':
      case 'IMMEDIATE_OR_CANCEL':
        return 'IOC';
      case 'S':
      case 'SESSION':
        return 'Session';
      case '1':
      case 'GTC':
      case 'GOOD_TILL_CANCEL':
        return 'GTC';
      case '6':
      case 'GTD':
      case 'GOOD_TILL_DATE':
        return 'GTD';
      default:
        return null;
    }
  }

  /// Maps UI Type labels (or raw FIX codes) to the exact OMS `execInst` values
  /// (`Placed→null`, `Park→S`, `Unpark→q`). Block options (`w`, `w S`, `w q`)
  /// are commented out until Block board trading is enabled.
  static String? execInstPayloadValue(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();
    switch (lower) {
      case 'placed':
        return null;
      case 'park':
      case 'suspend':
      case 's':
        return 'S';
      case 'unpark':
      case 'release':
      case 'q':
        return 'q';
      // Block options (temporarily disabled — uncomment when implementing Block):
      // case 'block':
      // case 'whole_or_none':
      // case 'w':
      //   return 'w';
      // case 'block park':
      // case 'whole_or_none_and_suspend':
      // case 'w s':
      //   return 'w S';
      // case 'block unpark':
      // case 'whole_or_none_and_release':
      // case 'w q':
      //   return 'w q';
      default:
        return trimmed;
    }
  }

  /// Maps backend `execInst` code back to the UI Type label.
  static String execInstLabelFromValue(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return 'Placed';
    switch (trimmed.toLowerCase()) {
      case 's':
      case 'park':
      case 'suspend':
        return 'Park';
      case 'q':
      case 'unpark':
      case 'release':
        return 'Unpark';
      // Block options (temporarily disabled — uncomment when implementing Block):
      // case 'w':
      // case 'block':
      // case 'whole_or_none':
      //   return 'Block';
      // case 'w s':
      // case 'block park':
      // case 'whole_or_none_and_suspend':
      //   return 'Block Park';
      // case 'w q':
      // case 'block unpark':
      // case 'whole_or_none_and_release':
      //   return 'Block Unpark';
      default:
        return 'Placed';
    }
  }

  /// Maps backend `ordType` (`MARKET_AT_BEST`, `LIMIT`, `MARKET`) back to the
  /// UI Order Type label (`Market At Best`, `Limit`, `Market`).
  static String? orderTypeLabelFromValue(String? raw) {
    final upper = (raw ?? '').trim().toUpperCase();
    switch (upper) {
      case 'LIMIT':
      case '2':
        return 'Limit';
      case 'MARKET':
      case '1':
        return 'Market';
      case 'MARKET_AT_BEST':
      case 'MARKET AT BEST':
      case 'Z':
        return 'Market At Best';
      default:
        return null;
    }
  }

  /// Single source of truth for non-Limit order pricing (UI, `%` allocation,
  /// Order Value, Confirm screen, and gateway payload):
  ///
  /// - **Limit**: returns `null` (use the user's typed price).
  /// - **Market (`OrdType = 1`) & Market At Best (`OrdType = Z`)** (same touchline rule):
  ///   - **BUY**: `bestAsk` (lowest sell in depth), else `0.0`
  ///   - **SELL**: `bestBid` (highest buy in depth), else `0.0`
  static ({double price, String sourceTag})? resolveAutoOrderPriceInfo({
    required String? orderType,
    required SideType2 side,
    required MarketModel market,
    required double? bestBuy,
    required double? bestSell,
  }) {
    if (isLimitOrderType(orderType)) return null;

    if (side == SideType2.BUY) {
      if (bestBuy != null && bestBuy.isFinite && bestBuy > 0) {
        return (price: bestBuy, sourceTag: 'best_ask');
      }
      return (price: 0.0, sourceTag: 'none');
    } else {
      if (bestSell != null && bestSell.isFinite && bestSell > 0) {
        return (price: bestSell, sourceTag: 'best_bid');
      }
      return (price: 0.0, sourceTag: 'none');
    }
  }

  /// Active auto-price metadata (`price` + `sourceTag`) for the Trade UI, or
  /// `null` when the order type is `Limit`.
  ({double price, String sourceTag})? get autoOrderPriceInfo =>
      resolveAutoOrderPriceInfo(
        orderType: selectOrderType,
        side: buySellTabActive,
        market: marketData,
        bestBuy: bestBuyPrice,
        bestSell: bestSellPrice,
      );

  /// A Limit order (BUY or SELL) uses the typed price: null here. Non-Limit
  /// orders (`Market` and `Market At Best`) hide the price input and resolve
  /// their price via [resolveAutoOrderPriceInfo].
  @override
  double? get autoOrderPrice => autoOrderPriceInfo?.price;

  /// Lowest sell price in the depth (best price to buy at).
  static double? bestAsk(List<MarketDepthModel> sells) {
    double? best;
    for (final level in sells) {
      final p = level.p;
      if (p != null && p > 0 && (best == null || p < best)) best = p;
    }
    return best;
  }

  /// Highest buy price in the depth (best price to sell at).
  static double? bestBid(List<MarketDepthModel> buys) {
    double? best;
    for (final level in buys) {
      final p = level.p;
      if (p != null && p > 0 && (best == null || p > best)) best = p;
    }
    return best;
  }

  void changeType(String data) {
    selectType = data;
    update(['trade_dropdowns']);
  }

  void changeValidity(String data) {
    selectValidity = data;
    update(['trade_dropdowns']);
  }

  // optionally explicit setters

  /// Depth price for [side] under B+1 (instant-match Limit prefill):
  /// - BUY  → Best Ask (lowest sell in shown depth)
  /// - SELL → Best Bid (highest buy in shown depth)
  double? _depthLimitPriceForSide(SideType2 side) {
    final p = side == SideType2.BUY ? bestBuyPrice : bestSellPrice;
    return (p != null && p.isFinite && p > 0) ? p : null;
  }

  /// Applies side-aware Limit price (Best Ask for BUY, Best Bid for SELL) or
  /// falls back to the stock's LTP/Close/Reference when depth is absent.
  void _applySideLimitPrice(SideType2 side) {
    final depthPrice = _depthLimitPriceForSide(side);
    if (depthPrice != null) {
      _limitPricePopulatedFromDepth = true;
      _priceCents = (depthPrice * 100).round().clamp(0, 1 << 31);
      _updateText();
      return;
    }
    _limitPricePopulatedFromDepth = false;
    final fallback = _fallbackInitialPrice ?? marketData.activePrice;
    if (fallback.isFinite && fallback > 0) {
      _priceCents = (fallback * 100).round().clamp(0, 1 << 31);
      _updateText();
    }
  }

  /// Call ONCE when page opens (or when marketData / stock selection changes).
  /// Resets the manual-edit guard and seeds Best Ask (BUY) / Best Bid (SELL)
  /// if depth is already available, otherwise falls back to [reference].
  @override
  void setInitialPrice(double? reference) {
    _userEditedTradePrice = false;
    _fallbackInitialPrice =
        (reference != null && reference.isFinite && reference > 0)
        ? reference
        : null;
    final depthPrice = _depthLimitPriceForSide(buySellTabActive);
    if (depthPrice != null) {
      _limitPricePopulatedFromDepth = true;
      _priceCents = (depthPrice * 100).round().clamp(0, 1 << 31);
    } else {
      _limitPricePopulatedFromDepth = false;
      final safeRef = (reference != null && reference.isFinite && reference > 0)
          ? reference
          : 0.0;
      _priceCents = (safeRef * 100).round().clamp(0, 1 << 31);
    }
    _updateText();
  }

  /// Populates the Limit price ONCE when the first valid depth snapshot arrives
  /// for the active stock/side, while never overwriting a user-edited or
  /// currently focused price field.
  @override
  void syncAutoLimitPriceOnFirstDepth() {
    if (_userEditedTradePrice || _limitPricePopulatedFromDepth) return;
    if (!isLimitOrderType(selectOrderType)) return;
    try {
      if (tradePriceFocusNode.hasFocus) return;
    } catch (_) {
      // Lightweight tests may leave FocusNode uninitialized.
    }
    final depthPrice = _depthLimitPriceForSide(buySellTabActive);
    if (depthPrice == null) return;
    _limitPricePopulatedFromDepth = true;
    _priceCents = (depthPrice * 100).round().clamp(0, 1 << 31);
    _updateText();
  }

  void incrementTradValue() {
    _userEditedTradePrice = true;
    _syncFromText();
    _priceCents = (_priceCents + 10).clamp(0, 1 << 31); // +0.10
    _updateText();
  }

  void decrementTradValue() {
    _userEditedTradePrice = true;
    _syncFromText();
    _priceCents = (_priceCents - 10).clamp(0, 1 << 31); // -0.10, not below 0
    _updateText();
  }

  /// Read current text safely into cents
  void _syncFromText() {
    final raw = tradPriceTextEditField.text.trim();
    final parsed = double.tryParse(raw.replaceAll(',', '')) ?? 0.0;
    if (!parsed.isFinite || parsed <= 0) {
      _priceCents = 0;
      return;
    }
    _priceCents = (parsed * 100).round().clamp(0, 1 << 31);
  }

  /// Write back as 2 decimals and keep cursor at end
  void _updateText() {
    final newText = (_priceCents / 100).toStringAsFixed(2);
    if (tradPriceTextEditField.text != newText) {
      tradPriceTextEditField.value = tradPriceTextEditField.value.copyWith(
        text: newText,
        selection: TextSelection.collapsed(offset: newText.length),
        composing: TextRange.empty,
      );
    }
    // No full update(): the field repaints itself and its listener
    // (calculateTotal) refreshes 'total_amount_update'. A bare update()
    // here rebuilt every home tab on each +/- tap.
  }

  void onRowTapUpdatePrice(double? price) {
    if (price != null) {
      _userEditedTradePrice = true;
      tradPriceTextEditField.text = price.toStringAsFixed(2);
    }
    update(['total_amount_update']);
  }

  void onChanged(String value) {
    _userEditedTradePrice = true;
    tradPrice = double.tryParse(value.trim().replaceAll(',', '')) ?? 0.0;
    // No full update() per keystroke; only the total depends on the price.
    calculateTotal();
  }

  @override
  void calculateTotal() {
    double qty =
        double.tryParse(qtyTextEditField.text.trim().replaceAll(',', '')) ??
        0.0;
    double price =
        autoOrderPrice ??
        (double.tryParse(
              tradPriceTextEditField.text.trim().replaceAll(',', ''),
            ) ??
            0.0);
    totalAmount = qty * price;
    update(['total_amount_update']);
  }

  void updateQuantity(String value) {
    final currentValue = int.tryParse(qtyTextEditField.text.trim()) ?? 0;
    final increment = (value == '1K')
        ? 1000
        : (int.tryParse(value.trim()) ?? 0);
    final total = (currentValue + increment).clamp(0, maxOrderQty);
    final nextText = total.toString();

    qtyTextEditField.value = qtyTextEditField.value.copyWith(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
      composing: TextRange.empty,
    );

    // আপনার লিসেনার অটোমেটিক calculateTotal() কল করবে এবং টোটাল আপডেট হবে।
  }

  void showBuySellDialog(BuildContext ctx, MarketIdentifier orderBookId) {
    showDialog(
      context: ctx,
      builder: (context) => AlertDialog(
        title: const Text("Choose Action"),
        content: const Text("Do you want to Buy or Sell?"),
        actions: [
          TextButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: HexColor("#22C665"),
            ),
            onPressed: () {
              Get.back();
              setBuySellActive(SideType2.BUY);
              goBottomNabBarPage(5, orderBookId);
            },
            child: Text(
              "Buy",
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: ColorConstants.white),
            ),
          ),
          AppSpace.spaceW10,
          TextButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: HexColor("#F70042"),
            ),
            onPressed: () {
              Get.back();
              setBuySellActive(SideType2.SELL);
              goBottomNabBarPage(5, orderBookId);
            },
            child: Text(
              "Sell",
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: ColorConstants.white),
            ),
          ),
        ],
      ),
    );
  }

  /// Best price to BUY at now: lowest sell (ask) in the shown market depth.
  double? get bestBuyPrice => bestAsk(shownMarket.sells);

  /// Best price to SELL at now: highest buy (bid) in the shown market depth.
  double? get bestSellPrice => bestBid(shownMarket.buys);

  /// Market depth of the exchange an order goes to (DSE or CSE), whatever
  /// exchange the page shows now.
  MarketFeedView _orderDepthFeed(String exchange) {
    if (!AppConfig.hasBothExchanges) return shownMarket;
    final isCse = exchange.toUpperCase() == 'CSE';
    return marketFeedForExchange(
          isCse ? StockExchange.cse : StockExchange.dse,
        ) ??
        shownMarket;
  }

  void orderConfirmSubmitted(
    SideType2 sideType,
    ActionsType action, {
    UserOrder? order,
    OrderConfirmHolder? confirmData,
  }) async {
    final effectiveExchange = confirmData?.exchange ?? orderExchange;
    // Best prices from this order's market depth right now (DSE rule: a
    // market order trades at the touchline: BUY at the best offer, SELL at
    // the best bid).
    final orderDepth = _orderDepthFeed(effectiveExchange);
    final bestBuy = bestAsk(orderDepth.sells); // lowest sell (best offer)
    final bestSell = bestBid(orderDepth.buys); // highest buy (best bid)
    printLog(
      '📊 Best price from market depth '
      '(${(confirmData?.marketData ?? marketData).shortName}, $effectiveExchange): '
      'BUY $bestBuy, SELL $bestSell',
    );
    // Not a Limit order: no price input, best price from the depth (0 allowed).
    final isMarketOrder =
        (confirmData?.orderType ?? selectOrderType)?.toUpperCase() != 'LIMIT';
    final effectiveIsCse = effectiveExchange.toUpperCase() == 'CSE';
    if (effectiveIsCse) {
      final code = userInfo.userDetail?.cseTraderCode;
      if (code == null || code.isEmpty) {
        _showOrderAlert(
          'Order not sent',
          HomeState.cseTraderCodeMissingMessage,
        );
        return;
      }
    }
    // Set the in-flight flag before any await, so a second tap cannot send a
    // second order while the first one is still being prepared.
    if (isOrderConfirmLoading) return;

    final effectiveQtyText = (confirmData?.qty ?? qtyTextEditField.text)
        .trim()
        .replaceAll(',', '');
    final effectivePriceText = confirmData?.price != null
        ? confirmData!.price!.toString()
        : tradPriceTextEditField.text.trim().replaceAll(',', '');
    final effectiveDisclosedText =
        (confirmData?.disclosedQty ?? disclosedQtyTextEditField.text)
            .trim()
            .replaceAll(',', '');
    final effectiveMinQtyText =
        (confirmData?.minQty ?? minQtyTextEditField.text).trim().replaceAll(
          ',',
          '',
        );

    final effectiveQty = int.tryParse(effectiveQtyText) ?? 0;
    if (!_orderQtyValid(effectiveQty)) return;
    if (!isMarketOrder && !_orderPriceValid(effectivePriceText)) return;

    final effectiveDisclosedQty = int.tryParse(effectiveDisclosedText) ?? 0;
    if (effectiveDisclosedQty > 0 && effectiveQty < effectiveDisclosedQty) {
      _showOrderAlert(
        'Order not sent',
        'Qty. cannot be less than Disclosed Qty. ($effectiveDisclosedQty)',
      );
      return;
    }
    final effectiveMinQty = int.tryParse(effectiveMinQtyText) ?? 0;
    if (effectiveMinQty > 0 && effectiveMinQty > effectiveQty) {
      _showOrderAlert(
        'Order not sent',
        'Min Qty. cannot be greater than Qty. ($effectiveQty)',
      );
      return;
    }

    isOrderConfirmLoading = true;
    update(['order_confirm_btn']);

    if (!await _orderNetworkAvailable()) {
      _endOrderConfirmLoading();
      return;
    }

    try {
      //  সেফটি চেক: যদি কোনো কারণে সকেট ডিসকানেক্ট হয়ে থাকে, তাহলে আবার কানেক্ট করে নিবে
      if (!isOrderConfirmConnected) {
        await _initializeOrderConfirmWebSocket();
        await _waitForOrderSocket();
      }

      // A send on a closed socket is dropped silently; tell the user instead.
      if (!isOrderConfirmConnected) {
        _endOrderConfirmLoading();
        _showOrderAlert(
          "Connection Failed",
          "Unable to connect to the trading server. Please try again.",
        );
        return;
      }

      final effectiveMarket = confirmData?.marketData ?? marketData;
      final effectiveOrderType = confirmData?.orderType ?? selectOrderType;
      final price =
          confirmData?.price ?? (double.tryParse(effectivePriceText) ?? 0.0);

      // Snapshot integrity: when the user reviewed & confirmed an explicit
      // price on TradeConfirmOrders (`confirmData.price`), ALWAYS send that
      // exact price even if live depth ticks moved while Confirm was open.
      // For direct submits (without confirm snapshot), resolve via Option 1:
      // Limit = typed price, Market BUY = Upper Circuit `dh` (with fallback),
      // Market SELL = Best Bid (with fallback), Market At Best = Best Ask/Bid.
      final double sendPrice;
      if (confirmData?.price != null) {
        sendPrice = confirmData!.price!;
      } else {
        final autoPriceInfo = resolveAutoOrderPriceInfo(
          orderType: effectiveOrderType,
          side: sideType,
          market: effectiveMarket,
          bestBuy: bestBuy,
          bestSell: bestSell,
        );
        sendPrice = autoPriceInfo?.price ?? price;
      }
      final reqBody = _buildReqBody(
        action,
        sideType,
        effectiveQty,
        sendPrice,
        confirmData: confirmData,
      );
      var actionData = action == ActionsType.ORDER
          ? reqBody.toJson()
          : reqBody.toJsonReplaceOrder();

      final encoded = jsonEncode(actionData);
      debugLog(() => '📤 Sending Order Data: $encoded');
      final sent = sendMessage(AppConfig.orderConfirmSocketId, encoded);
      if (!sent) {
        _endOrderConfirmLoading();
        _showOrderAlert(
          "Connection Failed",
          "Unable to send order to the trading server. Please try again.",
        );
        return;
      }
      _startOrderResponseTimeout();
    } catch (e) {
      _endOrderConfirmLoading();
      printLog('❌ WebSocket connection failed: $e');
    }
  }

  /// Waits up to 3 s for the order socket to report connected.
  @override
  Future<void> _waitForOrderSocket() async {
    for (var i = 0; i < 30 && !isOrderConfirmConnected; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
  }

  /// If the server never answers, release the button and tell the user to
  /// check the order list. The order is never re-sent automatically.
  void _startOrderResponseTimeout() {
    _orderResponseTimer?.cancel();
    _orderResponseTimer = Timer(const Duration(seconds: 15), () {
      if (!isOrderConfirmLoading) return;
      _endOrderConfirmLoading();
      _showOrderAlert(
        "No Response",
        "Order status is unknown. Please check the order list before placing it again.",
        color: Colors.orange,
      );
    });
  }

  @override
  int? _parseNullableInt(String value) {
    if (value.isEmpty || value == '0') return null;
    return int.tryParse(value);
  }

  OrderConfirmRequest _buildReqBody(
    ActionsType type,
    SideType2? side,
    dynamic qty,
    dynamic sendPrice, {
    OrderConfirmHolder? confirmData,
  }) {
    var traderCode = userInfo.userDetail?.traderCode;
    final boId = userInfo.userDetail?.boId?.toString() ?? '';
    final clientCode = userInfo.userDetail?.investorCode?.toString() ?? '';
    var traderId = userInfo.userDetail?.traderId;
    final effectiveMarket = confirmData?.marketData ?? marketData;
    final effectiveOrderType = confirmData?.orderType ?? selectOrderType;
    final effectiveValidity = confirmData?.validity ?? selectValidity;
    final effectiveType = confirmData?.type ?? selectType;
    final effectiveQty =
        int.tryParse(
          (confirmData?.qty ?? qtyTextEditField.text).trim().replaceAll(
            ',',
            '',
          ),
        ) ??
        0;
    final effectivePrice = (sendPrice is num)
        ? sendPrice.toDouble()
        : (confirmData?.price ??
              (double.tryParse(
                    tradPriceTextEditField.text.trim().replaceAll(',', ''),
                  ) ??
                  0.0));
    final effectiveDisclosedText =
        (confirmData?.disclosedQty ?? disclosedQtyTextEditField.text).trim();
    final effectiveMinQtyText =
        (confirmData?.minQty ?? minQtyTextEditField.text).trim();
    final effectiveExchange = confirmData?.exchange ?? orderExchange;
    final effectiveIsCse = effectiveExchange.toUpperCase() == 'CSE';
    final effectiveSession = confirmData?.session ?? orderSession;
    final effectiveCseTraderCode = effectiveIsCse
        ? userInfo.userDetail?.cseTraderCode
        : null;
    final wireOrderType = orderTypePayloadValue(effectiveOrderType);
    final wireTimeInForce = timeInForcePayloadValue(effectiveValidity);
    final wireExecInst = execInstPayloadValue(effectiveType);

    switch (type) {
      case ActionsType.ORDER:
        return OrderConfirmRequest(
          action: actionValues[type],
          traderPk: traderId,
          traderId: traderCode,
          boId: boId,
          clientCode: clientCode,
          branchId: userInfo.userDetail?.branchId,
          userId: userInfo.id,
          orderType: wireOrderType,
          qty: effectiveQty,
          price: effectivePrice,
          symbol: effectiveMarket.shortName,
          side: sideTypeEnumMap[side], // 'BUY':'SELL',
          isin: effectiveMarket.isinCode,
          assetClass: effectiveMarket.instrumentType,
          securityCode: effectiveMarket.ticker,
          orderBookId: effectiveMarket.orderBook,
          board: effectiveMarket.board,
          session: effectiveSession,
          exchange: effectiveExchange,
          cseTraderCode: effectiveCseTraderCode,
          category: effectiveMarket.shareType?.toUpperCase(),
          marketType: effectiveMarket.marketType,
          group: effectiveMarket.group?.toUpperCase(),
          timeInForce: wireTimeInForce,
          displayQty: _parseNullableInt(effectiveDisclosedText),
          execInst: wireExecInst,
          minQty: _parseNullableInt(effectiveMinQtyText),
        );
      case ActionsType.REPLACE_ORDER:
        return OrderConfirmRequest(
          action: actionValues[type],
          traderPk: userInfo.userDetail?.traderId,
          traderId: userInfo.userDetail?.traderCode,
          boId: boId,
          clientCode: clientCode,
          branchId: userInfo.userDetail?.branchId,
          userId: userInfo.id,
          orderType: wireOrderType,
          qty: effectiveQty,
          price: effectivePrice,
          symbol: effectiveMarket.shortName,
          side: sideTypeEnumMap[side], // 'BUY':'SELL',
          isin: effectiveMarket.isinCode,
          assetClass: effectiveMarket.instrumentType,
          securityCode: effectiveMarket.ticker,
          orderBookId: effectiveMarket.orderBook,
          board: effectiveMarket.board,
          session: effectiveSession,
          exchange: effectiveExchange,
          cseTraderCode: effectiveCseTraderCode,
          category: effectiveMarket.shareType?.toUpperCase(),
          marketType: effectiveMarket.marketType,
          group: effectiveMarket.group?.toUpperCase(),
          timeInForce: wireTimeInForce,
          displayQty: _parseNullableInt(effectiveDisclosedText),
          execInst: wireExecInst,
          minQty: _parseNullableInt(effectiveMinQtyText),
        );
      case ActionsType.CANCEL_ORDER:
        return OrderConfirmRequest();
      case ActionsType.ORDER_STATUS:
        return OrderConfirmRequest();
    }
  }

  @override
  void clearAllFields() {
    _userEditedTradePrice = false;
    _limitPricePopulatedFromDepth = false;
    tradPriceTextEditField.clear();
    disclosedQtyTextEditField.clear();
    qtyTextEditField.clear();
    minQtyTextEditField.clear();
  }

  /// Resets quantity-related fields whenever the selected Trade instrument
  /// changes so a quantity chosen for one stock never leaks onto another.
  @override
  void clearOrderQtyFields() {
    try {
      if (qtyTextEditField.text.isNotEmpty) {
        qtyTextEditField.clear();
      }
      if (disclosedQtyTextEditField.text.isNotEmpty) {
        disclosedQtyTextEditField.clear();
      }
      if (minQtyTextEditField.text.isNotEmpty) {
        minQtyTextEditField.clear();
      }
      totalAmount = 0.0;
      update(['total_amount_update']);
    } catch (_) {
      // Lightweight test doubles may leave late TextEditingControllers unset.
    }
  }
}
