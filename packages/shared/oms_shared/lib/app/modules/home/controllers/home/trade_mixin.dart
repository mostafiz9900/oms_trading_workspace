part of '../home_controller.dart';

/// Order entry for trade_widget: order type, price, quantity, submit.
mixin TradeMixin on HomeState {
  static const int maxOrderQty = 999999999;

  void setBuySellActive(SideType2 value) {
    buySellTabActive = value;
    update(['buy_sell_tab']);
    // Order value depends on the side (see [autoOrderPrice]).
    calculateTotal();
  }

  void changeOrderType(String data) {
    selectOrderType = data;
    update(['trade_dropdowns']);
    // Order value depends on the order type (see [autoOrderPrice]).
    calculateTotal();
  }

  /// A Limit order (BUY or SELL) uses the typed price: null here. Other order
  /// types need no price input (the Trade page hides it): BUY goes at the
  /// best buy price (lowest ask), SELL at the best sell price (highest bid)
  /// from the market depth, 0 when the depth has none (same rule as
  /// [orderConfirmSubmitted]).
  @override
  double? get autoOrderPrice {
    final orderType = selectOrderType;
    if (orderType == null || orderType.toUpperCase() == 'LIMIT') return null;
    return buySellTabActive == SideType2.SELL
        ? (bestSellPrice ?? 0.0)
        : (bestBuyPrice ?? 0.0);
  }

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

  /// Call ONCE when page opens (or when marketData arrives)
  @override
  void setInitialPrice(double? reference) {
    _priceCents = ((reference ?? 0.0) * 100).round();
    _updateText();
  }

  void incrementTradValue() {
    _syncFromText();
    _priceCents = (_priceCents + 10).clamp(0, 1 << 31); // +0.10
    _updateText();
  }

  void decrementTradValue() {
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
      tradPriceTextEditField.text = price.toStringAsFixed(2);
    }
    update(['total_amount_update']);
  }

  void onChanged(String value) {
    tradPrice = double.tryParse(value) ?? 0.0;
    // No full update() per keystroke; only the total depends on the price.
    calculateTotal();
  }

  @override
  void calculateTotal() {
    double qty = double.tryParse(qtyTextEditField.text) ?? 0.0;
    double price =
        autoOrderPrice ?? (double.tryParse(tradPriceTextEditField.text) ?? 0.0);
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

    final effectiveQtyText = (confirmData?.qty ?? qtyTextEditField.text).trim();
    final effectivePriceText = confirmData?.price != null
        ? confirmData!.price!.toString()
        : tradPriceTextEditField.text.trim();
    final effectiveDisclosedText =
        (confirmData?.disclosedQty ?? disclosedQtyTextEditField.text).trim();
    final effectiveMinQtyText =
        (confirmData?.minQty ?? minQtyTextEditField.text).trim();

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

      final effectiveOrderType = confirmData?.orderType ?? selectOrderType;
      final price =
          confirmData?.price ?? (double.tryParse(effectivePriceText) ?? 0.0);

      // Reference price for a non-Limit BUY: kept for later.
      // final effectiveMarket = confirmData?.marketData ?? marketData;
      // final marketPrice = effectiveMarket.reference;
      // final sendPrice =
      //     (effectiveOrderType?.toUpperCase() != 'LIMIT' &&
      //         sideType == SideType2.BUY)
      //     ? ((marketPrice != null && marketPrice > 0) ? marketPrice : price)
      //     : price;

      // Limit (BUY and SELL): the price the user typed.
      // Other order types (no price input): BUY at the best buy price, SELL
      // at the best sell price from the depth, 0 when there is none.
      final isLimit = effectiveOrderType?.toUpperCase() == 'LIMIT';
      final double sendPrice;
      if (isLimit) {
        sendPrice = price;
      } else if (sideType == SideType2.BUY) {
        sendPrice = bestBuy ?? 0.0;
      } else {
        sendPrice = bestSell ?? 0.0;
      }
      // const sendPrice =
      //     order_type !== 'LIMIT' && side === 'BUY'
      //       ? market_and_best_price
      //       : _.toNumber(price);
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
    var boId = "${userInfo.userDetail?.boId}";
    var clientCode = userInfo.userDetail?.investorCode;
    var traderId = userInfo.userDetail?.traderId;
    final effectiveMarket = confirmData?.marketData ?? marketData;
    final effectiveOrderType = confirmData?.orderType ?? selectOrderType;
    final effectiveQty =
        int.tryParse((confirmData?.qty ?? qtyTextEditField.text).trim()) ?? 0;
    final effectivePrice = (sendPrice is num)
        ? sendPrice.toDouble()
        : (confirmData?.price ??
              (double.tryParse(tradPriceTextEditField.text.trim()) ?? 0.0));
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

    switch (type) {
      case ActionsType.ORDER:
        return OrderConfirmRequest(
          action: actionValues[type],
          traderPk: traderId,
          traderId: traderCode,
          boId: boId,
          clientCode: '$clientCode',
          branchId: userInfo.userDetail?.branchId,
          userId: userInfo.id,
          orderType: effectiveOrderType?.toUpperCase(),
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
          timeInForce: "0",
          displayQty: _parseNullableInt(effectiveDisclosedText),
          minQty: _parseNullableInt(effectiveMinQtyText),
        );
      case ActionsType.REPLACE_ORDER:
        return OrderConfirmRequest(
          action: actionValues[type],
          traderPk: userInfo.userDetail?.traderId,
          traderId: userInfo.userDetail?.traderCode,
          boId: "${userInfo.userDetail?.boId}",
          clientCode: '$clientCode',
          branchId: userInfo.userDetail?.branchId,
          userId: userInfo.id,
          orderType: effectiveOrderType?.toUpperCase(),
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
          timeInForce: "0",
          displayQty: _parseNullableInt(effectiveDisclosedText),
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
