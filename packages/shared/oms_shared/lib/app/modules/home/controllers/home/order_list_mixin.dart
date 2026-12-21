part of '../home_controller.dart';

/// Orders for order_list_tab_widget: list, modify, cancel, confirmations.
mixin OrderListMixin on HomeState {
  /// After an order succeeds: back to the Home page already in the stack
  /// (its controllers stay), closing the confirm screen(s) above it. It used
  /// to put a new Home on top (offNamed), which left the old screens and a
  /// second Home underneath; Back then disposed that Home's controllers and
  /// the app hung. A new Home only when none is in the stack.
  void _backToHome() {
    final pages = Get.rootController.rootDelegate.activePages;
    if (pages.any((page) => page.route?.name == Routes.HOME)) {
      Get.until((page) => page.name == Routes.HOME);
    } else {
      Get.offAllNamed(Routes.HOME);
    }
  }

  /// Stock of [orderBookId] in the selected exchange's feed: the CSE feed
  /// (its own service) while a house on both exchanges has CSE selected,
  /// else this controller's lists — a single-exchange house (DSE only or
  /// CSE only) has just that one feed, and CseMarketService does not run.
  MarketModel _marketForOrderBook(
    MarketIdentifier orderBookId, {
    ExchangeScope scope = ExchangeScope.quoteTrade,
  }) {
    final isCse = isCseOrderFor(scope);
    if (!isCse || !_cseFeedApart) {
      return getMarketByOrderBookId(orderBookId, isCse: isCse);
    }
    final quotes = Get.find<CseMarketService>().quotes;
    final exactMatch = quotes.firstWhereOrNull(
      (m) => sameMarketOrderBook(m.orderBook, orderBookId, isCse: true),
    );
    return exactMatch ?? MarketModel();
  }

  /// Symbol of [orderBookId] for cancel / status (CSE feed while CSE is shown).
  String _symbolForOrderBook(
    MarketIdentifier? orderBookId, {
    ExchangeScope scope = ExchangeScope.quoteTrade,
    String? fallbackName,
  }) {
    final isCse = isCseOrderFor(scope);
    final String? found;
    if (isCse && _cseFeedApart) {
      final quotes = Get.find<CseMarketService>().quotes;
      found = quotes
          .firstWhereOrNull(
            (m) => sameMarketOrderBook(m.orderBook, orderBookId, isCse: true),
          )
          ?.shortName;
    } else {
      found = marketListAll
          .firstWhereOrNull(
            (market) => sameMarketOrderBook(
              market.orderBook,
              orderBookId,
              isCse: isCse,
            ),
          )
          ?.shortName;
    }
    if (found != null && found.isNotEmpty) return found;
    return fallbackName?.trim() ?? '';
  }

  /// False (and the user is told) when [order] is on the other exchange.
  bool _orderOnSelectedExchange(
    UserOrder order, {
    ExchangeScope scope = ExchangeScope.quoteTrade,
  }) {
    if (canActOnOrder(order, scope: scope)) return true;
    _showOrderAlert(
      'Order not sent',
      orderOnOtherExchangeMessage(order, scope: scope),
    );
    return false;
  }

  void changeOrderTypeOrderList(String data) {
    selectOrderType = data;
    update([AppConstants.orderList]);
  }

  void changeTypeOrderList(String data) {
    selectType = data;
    update([AppConstants.orderList]);
  }

  void changeValidityOrderList(String data) {
    selectValidity = data;
    update([AppConstants.orderList]);
  }

  // =========================================================================
  // =========================================================================
  @override
  void _handleOrderConfirmMessage(String message) {
    debugLog(() => ' RAW Socket Message: $message');

    try {
      final jsonResponse = jsonDecode(message);

      //  Safe Type Casting
      final messageType = jsonResponse['message_type']?.toString();
      final dataPayload = jsonResponse['data'];
      final alertPayload = jsonResponse['alert'];

      final rawMessage = jsonResponse['message'];
      String messageText = "Unknown Error";
      if (rawMessage is List && rawMessage.isNotEmpty) {
        messageText = rawMessage[0]
            .toString(); // যদি Array হয়, তবে প্রথম এররটি নিবে
      } else if (rawMessage != null) {
        messageText = rawMessage.toString(); // যদি সাধারণ String হয়
      }

      //  DRY Principle: ব্যাকগ্রাউন্ড ইভেন্ট (connection/alert) ছাড়া বাকি সব রেসপন্সেই লোডিং অফ হবে
      if (messageType != AppConstants.connection &&
          messageType != 'connection' &&
          messageType != AppConstants.alert &&
          messageType != 'alert') {
        _endOrderConfirmLoading();
      }

      //  Switch-Case Architecture
      switch (messageType) {
        // ==========================================
        // 🟢 ১. Connection State
        // ==========================================
        case AppConstants.connection:
          printLog('✅ Order Socket Connected');
          _orderListRefreshTimer?.cancel();
          _orderListRefreshTimer = null;

          if (alertPayload is List) {
            orderAlertsList = alertPayload
                .map((item) => OrderAlertModel.fromJson(item))
                .toList();
          }

          if (dataPayload is List) {
            userOrder = UserOrderModel.fromJson(jsonResponse);
            userOrderList = dataPayload
                .map((order) => UserOrder.fromJson(order))
                .toList();
            printLog('📦 Initial Orders loaded: ${userOrderList.length}');
          }

          isLoadingUserOrder = false;
          update([AppConstants.orderList, AppConstants.orderAlertsUpdate]);
          break;

        // ==========================================
        // 🟢 ২. Order Submitted Success
        // ==========================================
        case AppConstants.orderSubmitted:
          printLog("✅ Order Success: $messageText");

          Get.snackbar(
            "Success",
            messageText.isNotEmpty
                ? messageText
                : "Action completed successfully.",
            backgroundColor: Colors.green,
            colorText: Colors.white,
          );

          clearAllFields();
          currentIndex = 4;
          currentTabIndexPortfolio = 1;
          tabHistory.remove(4);
          tabHistory.add(4);
          refreshUserOrderList();
          update(['portfolio_tab']);
          update();
          if (Get.currentRoute != Routes.HOME) {
            printLog('🔄 Back to Home from: ${Get.currentRoute}');
            _backToHome();
          } else {
            printLog('🏠 User is already on Home Page. Skipping navigation.');
          }
          break;
        // ==========================================
        // ==========================================
        case AppConstants.orderError:
          printLog("❌ Order Error: $messageText");
          // Replaces the message on screen (GetX queued one per reply).
          _showOrderAlert("Order Failed", messageText);
          update();
          break;

        // ==========================================
        // 🗑️ ৪. Order Report Remove
        // ==========================================
        case AppConstants.orderReportRemove:
          if (messageText != "Unknown Error" && messageText.isNotEmpty) {
            Get.snackbar(
              "Order Removed",
              messageText,
              backgroundColor: Colors.orange,
              colorText: Colors.white,
            );
          }
          if (dataPayload is Map<String, dynamic>) {
            _removeOrderFromList(UserOrder.fromJson(dataPayload));
          }
          update([AppConstants.orderList]);
          break;

        // ==========================================
        // 🔔 ৫. Single Alert
        // ==========================================
        case AppConstants.alert:
          if (dataPayload is Map<String, dynamic>) {
            orderAlertsList.insert(0, OrderAlertModel.fromJson(dataPayload));
            if (orderAlertsList.length > 500) {
              orderAlertsList.removeRange(500, orderAlertsList.length);
            }
            debugLog(
              () => '🔔 New Single Alert Added: ${dataPayload['status']}',
            );
          }
          update([AppConstants.orderAlertsUpdate]);
          break;

        // ==========================================
        // ==========================================
        case AppConstants.orderReport:
          if (dataPayload is Map<String, dynamic>) {
            final rejectionReason = dataPayload['rejectionReason']?.toString();
            if (rejectionReason != null && rejectionReason.isNotEmpty) {
              Get.snackbar(
                "Order Rejected",
                rejectionReason,
                backgroundColor: Colors.red,
                colorText: Colors.white,
              );
            }
            _updateOrInsertOrder(UserOrder.fromJson(dataPayload));
          }
          update([AppConstants.orderList]);
          break;

        // ==========================================
        // 📊 ৭. Order Status
        // ==========================================
        case AppConstants.orderStatus: // অথবা case 'order_status':
          printLog("✅ orderStatus Success Received");

          if (dataPayload is Map<String, dynamic>) {
            // এরর মেসেজ থাকলে দেখাবে
            final rejectionReason = dataPayload['rejectionReason']?.toString();
            if (rejectionReason != null && rejectionReason.isNotEmpty) {
              Get.snackbar(
                "Status Error",
                rejectionReason,
                backgroundColor: Colors.red,
                colorText: Colors.white,
              );
            }

            // সাকসেস হলে ডিটেইলস পেজে পাঠাবে
            final execType =
                dataPayload['execType'] ?? dataPayload['exec_type'];
            if (execType == 'ORDER_STATUS' || execType != null) {
              orderStatusDetails = OrderStatusDetailsModel.fromJson(
                dataPayload,
              );

              clearAllFields(); //  আপনার রিকোয়ারমেন্ট অনুযায়ী ফিল্ড ক্লিয়ার করা হলো
              Get.to(
                () => OrderStatusDetailsView(order: orderStatusDetails),
                fullscreenDialog: true,
              );
            }
          }
          update([AppConstants.orderList]);
          break;

        // ==========================================
        // 🚫 ৮. Session Reject
        // ==========================================
        case 'session_reject':
          String rejectMsg = (dataPayload is Map<String, dynamic>)
              ? (dataPayload['reason']?.toString() ?? "Session Rejected")
              : "Session Rejected";
          Get.snackbar(
            "Session Error",
            rejectMsg,
            backgroundColor: Colors.red,
            colorText: Colors.white,
          );
          update();
          break;

        // ==========================================
        // ⚠️ Default / Unknown Type
        // ==========================================
        default:
          printLog('⚠️ Unknown Message Type received: $messageType');
          break;
      }
    } catch (e) {
      _orderResponseTimer?.cancel();
      isOrderConfirmLoading = false;
      isLoadingUserOrder = false;
      update([AppConstants.orderList, 'order_confirm_btn']);
      printLog("❌ Error parsing socket message: $e");
    }
  }

  // =========================================================================
  // =========================================================================

  void _removeOrderFromList(UserOrder singleData) {
    final clientId = singleData.clientOrderId?.trim();
    if (clientId == null || clientId.isEmpty) return;

    // Replace the data list immutably so memoized Order List caches detect removal.
    if (userOrder.data != null) {
      final updated = userOrder.data!
          .where((element) => element.clientOrderId?.trim() != clientId)
          .toList();
      userOrder = userOrder.copyWith(data: updated);
    }
    // Remove from active list
    userOrderList.removeWhere((e) => e.clientOrderId?.trim() == clientId);
  }

  void _updateOrInsertOrder(UserOrder singleData) {
    final clientId = singleData.clientOrderId?.trim();
    if (clientId == null || clientId.isEmpty) return;

    //  ১. Update Main Model (userOrder) efficiently
    final currentData = userOrder.data ?? [];
    final modelIndex = currentData.indexWhere(
      (e) => e.clientOrderId?.trim() == clientId,
    );

    if (modelIndex != -1) {
      // Create a mutable copy, update it, and pass it to copyWith (More efficient than .map)
      final newData = List<UserOrder>.from(currentData);
      newData[modelIndex] = singleData;
      userOrder = userOrder.copyWith(data: newData);
    } else {
      userOrder = userOrder.copyWith(data: [singleData, ...currentData]);
    }

    final listIndex = userOrderList.indexWhere(
      (e) => e.clientOrderId?.trim() == clientId,
    );
    if (listIndex != -1) {
      userOrderList[listIndex] = singleData;
    } else {
      userOrderList.insert(0, singleData); // New orders go to the top
    }
  }

  //  আপনার ডুপ্লিকেট সকেট মুছে ফেলা হলো। এখন এটি শুধু কমন সকেটটি কানেক্ট করবে।
  @override
  Future<void> getUserOrder() async {
    printLog('Fetching User Orders...');
    isLoadingUserOrder = true;
    update([AppConstants.orderList]);

    // যদি আগে থেকে কানেক্ট করা না থাকে, তবে কানেকশন তৈরি করবে
    if (!isOrderConfirmConnected) {
      await _initializeOrderConfirmWebSocket();
    } else {
      isLoadingUserOrder = false;
      update([AppConstants.orderList]);
    }
  }

  /// The order socket sends the current order snapshot on connection. Refresh
  /// that snapshot after the server accepts an order so the Orders tab shows it.
  void refreshUserOrderList() {
    isLoadingUserOrder = true;
    update([AppConstants.orderList]);
    _orderListRefreshTimer?.cancel();
    _orderListRefreshTimer = Timer(const Duration(seconds: 12), () {
      if (isClosed || !isLoadingUserOrder) return;
      isLoadingUserOrder = false;
      update([AppConstants.orderList]);
    });
    WebSocketService.instance.forceReconnect(AppConfig.orderConfirmSocketId);
  }

  void orderDuplicateSubmitted(
    ActionsType action, {
    UserOrder? order,
    ExchangeScope scope = ExchangeScope.quoteTrade,
  }) async {
    if (order != null && !_orderOnSelectedExchange(order, scope: scope)) return;
    if (_blockCseOrderWithoutTraderCode(scope: scope)) return;
    final actionKey =
        'dup:${order?.clientOrderId ?? order?.orderId ?? order?.hashCode}';
    if (!_inFlightOrderActions.add(actionKey)) return;
    try {
      //  ১. ইন্টারনেট চেক
      if (!await _orderNetworkAvailable()) return;

      //  ২. অর্ডার ডেটা ভ্যালিডেশন
      if (order == null) {
        printLog(
          '❌ Error: Cannot duplicate order because original order data is missing.',
        );
        return;
      }

      var clientCode = userInfo.userDetail?.investorCode ?? '';
      final safeOrderBookId = order.orderBookId ?? 0;
      final marketFindByOrderBookId = _marketForOrderBook(
        safeOrderBookId,
        scope: scope,
      );

      //  ৩. মার্কেট ডেটা ভ্যালিডেশন
      if (marketFindByOrderBookId.orderBook == null ||
          marketFindByOrderBookId.shortName == null) {
        printLog(
          '❌ Error: Market data not found for OrderBookId: $safeOrderBookId',
        );
        Get.snackbar(
          "Invalid Market Data",
          "Market data not found for this order. Please try again.",
          backgroundColor: Colors.red,
          colorText: Colors.white,
        );
        return; // অবৈধ ডেটা সকেটে পাঠানো বন্ধ করা হলো
      }

      // .parse এর বদলে .tryParse ব্যবহার করা হয়েছে, যাতে null/ফাঁকা আসলে ক্র্যাশ না করে 0.0 বসিয়ে দেয়।
      var price = double.tryParse('${order.limit}') ?? 0.0;
      var qty = int.tryParse('${order.sentQty}') ?? 0;
      if (!_orderQtyValid(qty)) return;

      OrderConfirmRequest requestBody = OrderConfirmRequest(
        action: actionValues[action],
        traderPk: userInfo.userDetail?.traderId,
        traderId: userInfo.userDetail?.traderCode,
        boId: "${userInfo.userDetail?.boId}",
        clientCode: clientCode,
        branchId: userInfo.userDetail?.branchId,
        userId: userInfo.id,
        orderType: TradeMixin.orderTypePayloadValue(order.ordType),
        qty: qty,
        price: price,
        symbol: marketFindByOrderBookId.shortName,
        side: order.side, // 'BUY':'SELL',
        isin: marketFindByOrderBookId.isinCode,
        assetClass: marketFindByOrderBookId.instrumentType,
        securityCode: marketFindByOrderBookId.ticker,
        orderBookId: marketFindByOrderBookId.orderBook,
        board: marketFindByOrderBookId.board,
        session: orderSessionFor(scope),
        exchange: orderExchangeFor(scope),
        cseTraderCode: orderCseTraderCodeFor(scope),
        category: marketFindByOrderBookId.shareType?.toUpperCase(),
        marketType: marketFindByOrderBookId.marketType,
        group: marketFindByOrderBookId.group?.toUpperCase(),
        timeInForce: TradeMixin.timeInForcePayloadValue(order.timeInForce),
        displayQty: order.displayQty == 0 ? null : order.displayQty,
        execInst: TradeMixin.execInstPayloadValue(order.execInst),
        minQty: order.minQty == 0 ? null : order.minQty,
      );

      final jsonRequest = jsonEncode(requestBody.toJson());
      debugLog(() => '📤 Sending duplicate order: $jsonRequest');

      //  ৫. Socket Connection Check & Auto-Reconnect
      if (!isSocketConnected(AppConfig.orderConfirmSocketId)) {
        printLog('🔌 Order Socket is disconnected. Reconnecting...');
        await _initializeOrderConfirmWebSocket();
        await _waitForOrderSocket();
      }

      if (!isSocketConnected(AppConfig.orderConfirmSocketId)) {
        await _showOrderAlert(
          "Connection Failed",
          "Unable to connect to the trading server. Please try again.",
        );
        return; // ডেটা সেন্ড করবে না
      }

      //  ৭. Send Data via Common Socket
      if (!sendMessage(AppConfig.orderConfirmSocketId, jsonRequest)) {
        await _showOrderAlert(
          "Connection Failed",
          "Unable to send duplicate order. Please try again.",
        );
        return;
      }
      printLog('✅ Duplicate order request sent successfully.');

      currentTabIndexPortfolio = 1;
      update([AppConstants.orderList, 'portfolio_tab']);
    } catch (e) {
      printLog('❌ Unknown exception during duplicate order: $e');
      Get.snackbar(
        "Submission Failed",
        "Failed to send duplicate order. Please try again.",
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    } finally {
      _inFlightOrderActions.remove(actionKey);
    }

    update();
  }

  void orderConfirmSubmittedReplaceOrder(
    SideType2 sideType,
    ActionsType action, {
    UserOrder? order,
    ExchangeScope scope = ExchangeScope.quoteTrade,
    String? priceText,
    String? qtyText,
    String? disclosedQtyText,
    String? minQtyText,
    String? orderType,
    String? validityText,
    String? typeText,
  }) async {
    if (order != null && !_orderOnSelectedExchange(order, scope: scope)) return;
    if (_blockCseOrderWithoutTraderCode(scope: scope)) return;
    final actionKey =
        'replace:${order?.clientOrderId ?? order?.orderId ?? order.hashCode}';
    if (!_inFlightOrderActions.add(actionKey)) return;
    try {
      //  1. SAFEGUARD: Check internet
      if (!await _orderNetworkAvailable()) return;

      //  2. SAFEGUARD: A replace order MUST have an existing order to replace.
      if (order == null || order.orderId == null || order.orderId!.isEmpty) {
        printLog(
          '❌ Error: Cannot replace order because original order data is missing.',
        );
        Get.snackbar(
          "Invalid Order",
          "Cannot replace this order because original data is missing.",
          backgroundColor: Colors.red,
          colorText: Colors.white,
        );
        return;
      }

      printLog('🔄 Initiating Replace Order Request...');

      //  3. SAFEGUARD: Handle orderBookId safely.
      final safeOrderBookId = order.orderBookId ?? 0;
      final marketFindByOrderBookId = _marketForOrderBook(
        safeOrderBookId,
        scope: scope,
      );

      //  4. SAFEGUARD: Check if market data was actually found
      if (marketFindByOrderBookId.orderBook == null ||
          marketFindByOrderBookId.shortName == null) {
        printLog(
          '❌ Error: Market data not found for OrderBookId: $safeOrderBookId',
        );
        Get.snackbar(
          "Invalid Market Data",
          "Market data not found for this order. Please try again.",
          backgroundColor: Colors.red,
          colorText: Colors.white,
        );
        return; // Stop execution here. Do not send invalid data to the socket!
      }

      final userDetail = userInfo.userDetail;
      final traderCode = userDetail?.traderCode ?? '';
      final boId = userDetail?.boId ?? '';
      final clientCode = userDetail?.investorCode ?? '';

      //  5. SAFEGUARD: Ensure price and qty are parsed safely.
      final effectivePriceText = (priceText ?? tradPriceTextEditField.text)
          .trim()
          .replaceAll(',', '');
      final effectiveQtyText = (qtyText ?? qtyTextEditField.text).trim();
      final effectiveDisclosedQtyText =
          (disclosedQtyText ?? disclosedQtyTextEditField.text).trim();
      final effectiveMinQtyText = (minQtyText ?? minQtyTextEditField.text)
          .trim();
      final effectiveOrderType = orderType ?? selectOrderType;

      final price = double.tryParse(effectivePriceText) ?? 0.0;
      if (TradeMixin.isLimitOrderType(effectiveOrderType) && price <= 0) {
        await _showOrderAlert('Order not sent', HomeState.zeroPriceMessage);
        return;
      }
      final qty = int.tryParse(effectiveQtyText) ?? 0;
      if (!_orderQtyValid(qty)) return;
      final filledQty = order.cumQty ?? 0;
      if (filledQty > 0 && qty <= filledQty) {
        Get.snackbar(
          'Invalid Quantity',
          'Qty. must be greater than filled qty ($filledQty). Min qty: ${filledQty + 1}',
          backgroundColor: Colors.red,
          colorText: Colors.white,
        );
        return;
      }
      final disclosedQty = _parseNullableInt(effectiveDisclosedQtyText);
      if (disclosedQty != null && disclosedQty > qty) {
        Get.snackbar(
          'Invalid Quantity',
          'Qty. cannot be less than Disclosed Qty. ($disclosedQty)',
          backgroundColor: Colors.red,
          colorText: Colors.white,
        );
        return;
      }
      final minQty = _parseNullableInt(effectiveMinQtyText);
      if (minQty != null && minQty > qty) {
        Get.snackbar(
          'Invalid Quantity',
          'Qty. cannot be less than Min Qty. ($minQty)',
          backgroundColor: Colors.red,
          colorText: Colors.white,
        );
        return;
      }

      // Match Trade page's unified Market / Market At Best touchline rule:
      // use live bestAsk/bestBid only when the loaded depth matches this exact
      // instrument, else 0.0 (never stale reference/YCP or old order.limit).
      final double sendPrice;
      if (TradeMixin.isLimitOrderType(effectiveOrderType)) {
        sendPrice = price;
      } else {
        final depthMatchesOrder = sameMarketOrderBook(
          marketData.orderBook,
          marketFindByOrderBookId.orderBook,
          isCse: isCseOrderFor(scope),
        );
        final resolved = TradeMixin.resolveAutoOrderPriceInfo(
          orderType: effectiveOrderType,
          side: sideType,
          market: marketFindByOrderBookId,
          bestBuy: depthMatchesOrder ? TradeMixin.bestAsk(shownMarket.sells) : null,
          bestSell: depthMatchesOrder ? TradeMixin.bestBid(shownMarket.buys) : null,
        );
        sendPrice = resolved?.price ?? 0.0;
      }

      final requestBody = OrderConfirmRequest(
        action: actionValues[action],
        traderPk: userDetail?.traderId,
        traderId: traderCode,
        boId: boId,
        clientCode: clientCode,
        orderId: order.orderId ?? '',
        clientOrderId: order.clientOrderId ?? '',
        branchId: userDetail?.branchId,
        userId: userInfo.id,
        orderType: TradeMixin.orderTypePayloadValue(effectiveOrderType),
        qty: qty,
        price: sendPrice,
        symbol: marketFindByOrderBookId.shortName,
        side: sideTypeEnumMap[sideType],
        isin: marketFindByOrderBookId.isinCode,
        assetClass: marketFindByOrderBookId.instrumentType,
        securityCode: marketFindByOrderBookId.ticker,
        orderBookId: marketFindByOrderBookId.orderBook,
        board: marketFindByOrderBookId.board,
        session: orderSessionFor(scope),
        exchange: orderExchangeFor(scope),
        cseTraderCode: orderCseTraderCodeFor(scope),
        category: marketFindByOrderBookId.shareType?.toUpperCase(),
        marketType: marketFindByOrderBookId.marketType,
        group: marketFindByOrderBookId.group?.toUpperCase(),
        timeInForce: TradeMixin.timeInForcePayloadValue(
          validityText ?? order.timeInForce ?? selectValidity,
        ),
        displayQty: disclosedQty,
        // Never fall back to the Trade tab's `selectType`: a normal Placed order
        // has `order.execInst == null` and must stay Placed (`execInst: null`).
        execInst: TradeMixin.execInstPayloadValue(typeText ?? order.execInst),
        minQty: minQty,
      );

      final jsonRequest = jsonEncode(requestBody.toJsonReplaceOrder());
      printWrapped('📤 Sending replace order: $jsonRequest');

      //  6. SAFEGUARD: Socket Connection Check & Auto-Reconnect
      if (!isSocketConnected(AppConfig.orderConfirmSocketId)) {
        printLog('🔌 Order Socket is disconnected. Reconnecting...');
        await _initializeOrderConfirmWebSocket();
        await _waitForOrderSocket();
      }

      if (!isSocketConnected(AppConfig.orderConfirmSocketId)) {
        await _showOrderAlert(
          "Connection Failed",
          "Unable to connect to the trading server. Please try again.",
        );
        return; // ডেটা সেন্ড করবে না
      }

      //  8. Send Data via Common Socket
      if (!sendMessage(AppConfig.orderConfirmSocketId, jsonRequest)) {
        await _showOrderAlert(
          "Connection Failed",
          "Unable to send order modification. Please try again.",
        );
        return;
      }
      printLog('✅ Replace order request sent successfully.');

      // Only update UI if the send attempt didn't throw an error
      currentTabIndexPortfolio = 1;
      update([AppConstants.orderList, 'portfolio_tab']);
    } catch (e) {
      printLog('❌ WebSocket send failed: $e');
      Get.snackbar(
        "Modification Failed",
        "Failed to send order modification. Please try again.",
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    } finally {
      _inFlightOrderActions.remove(actionKey);
    }
  }

  void orderCancelSubmitted(
    String action,
    UserOrder order, {
    ExchangeScope scope = ExchangeScope.quoteTrade,
  }) async {
    if (!_orderOnSelectedExchange(order, scope: scope)) return;
    if (_blockCseOrderWithoutTraderCode(scope: scope)) return;
    final actionKey =
        'cancel:${order.clientOrderId ?? order.orderId ?? order.hashCode}';
    if (!_inFlightOrderActions.add(actionKey)) return;
    try {
      //  ১. ইন্টারনেট চেক
      if (!await _orderNetworkAvailable()) return;

      if (order.orderId == null || order.orderId!.isEmpty) {
        printLog('❌ Error: Cannot cancel order because Order ID is missing.');
        Get.snackbar(
          "Invalid Order",
          "Cannot cancel this order because the Order ID is missing.",
          backgroundColor: Colors.red,
          colorText: Colors.white,
        );
        return;
      }

      printLog('🔄 Initiating Order Cancel Request...');

      var clientCode = userInfo.userDetail?.investorCode ?? '';

      //  ৩. Symbol (shortName) বের করা হচ্ছে
      final shortName = _symbolForOrderBook(
        order.orderBookId,
        scope: scope,
        fallbackName: order.name,
      );

      if (shortName.isEmpty) {
        printLog(
          '⚠️ Warning: ShortName (Symbol) not found for OrderBookId: ${order.orderBookId}',
        );
      }

      UpdateOrderHolder requestBody = UpdateOrderHolder(
        action: action,
        traderId: userInfo.userDetail?.traderCode,
        boId: "${userInfo.userDetail?.boId}",
        clientCode: clientCode,
        userId: userInfo.id,
        symbol: shortName,
        side: order.side ?? '', // Safe null check
        orderId: order.orderId ?? '',
        origClientOrderId: order.clientOrderId ?? "",
        clientOrderId: "", // ক্যান্সেলের সময় নতুন ক্লায়েন্ট আইডি লাগে না
        session: orderSessionFor(scope),
        exchange: orderExchangeFor(scope),
        cseTraderCode: orderCseTraderCodeFor(scope),
      );

      final jsonRequest = jsonEncode(requestBody.toJson());
      debugLog(() => '📤 Sending Cancel Order: $jsonRequest');

      //  ৪. Socket Connection Check & Auto-Reconnect
      if (!isSocketConnected(AppConfig.orderConfirmSocketId)) {
        printLog('🔌 Order Socket is disconnected. Reconnecting...');
        await _initializeOrderConfirmWebSocket();
        await _waitForOrderSocket();
      }

      if (!isSocketConnected(AppConfig.orderConfirmSocketId)) {
        await _showOrderAlert(
          "Connection Failed",
          "Unable to connect to the trading server. Please try again.",
        );
        return; // ডেটা সেন্ড করবে না
      }

      //  ৬. Send Data via Common Socket
      if (!sendMessage(AppConfig.orderConfirmSocketId, jsonRequest)) {
        await _showOrderAlert(
          "Connection Failed",
          "Unable to send cancel request. Please try again.",
        );
        return;
      }
      printLog('✅ Cancel order request sent successfully.');

      // 🔄 UI Update
      currentTabIndexPortfolio = 1;
      update([AppConstants.orderList, 'portfolio_tab']);
    } catch (e) {
      printLog('❌ Unknown exception during order cancel: $e');
      Get.snackbar(
        "Cancellation Failed",
        "Failed to send cancel request. Please try again.",
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    } finally {
      _inFlightOrderActions.remove(actionKey);
    }
  }

  void orderStatusChangeConfirmSubmitted(
    ActionsType action,
    UserOrder order, {
    ExchangeScope scope = ExchangeScope.quoteTrade,
  }) async {
    if (!_orderOnSelectedExchange(order, scope: scope)) return;
    if (_blockCseOrderWithoutTraderCode(scope: scope)) return;
    //  ১. ইন্টারনেট চেক
    if (!await _orderNetworkAvailable()) return;

    printLog('🔄 Initiating Order Status Change Request...');

    var traderCode = userInfo.userDetail?.traderCode ?? '';
    var boId = userInfo.userDetail?.boId ?? '';

    //  ২. Symbol (shortName) বের করা হচ্ছে
    final shortName = _symbolForOrderBook(
      order.orderBookId,
      scope: scope,
      fallbackName: order.name,
    );

    if (shortName.isEmpty) {
      printLog(
        '⚠️ Warning: ShortName (Symbol) not found for OrderBookId: ${order.orderBookId}',
      );
    }

    //  ৩. Request Body তৈরি
    var requestBody = {
      'action': actionValues[action],
      'trader_id': traderCode,
      'request_sender': boId,
      'client_order_id': order.clientOrderId,
      'symbol': shortName,
      'side': order.side,
      'session': orderSessionFor(scope),
      'exchange': orderExchangeFor(scope),
      'cse_trader_code': orderCseTraderCodeFor(scope),
    };

    final jsonRequest = jsonEncode(requestBody);
    printWrapped('📤 Sending Status Change Request: $jsonRequest');

    try {
      //  ৪. Socket Connection Check & Auto-Reconnect
      if (!isSocketConnected(AppConfig.orderConfirmSocketId)) {
        printLog('🔌 Order Socket is disconnected. Reconnecting...');
        await _initializeOrderConfirmWebSocket();
        await _waitForOrderSocket();
      }

      //  ৫. Final Verification
      if (!isSocketConnected(AppConfig.orderConfirmSocketId)) {
        await _showOrderAlert(
          "Connection Failed",
          "Unable to connect to the trading server. Please try again.",
        );
        return; // ডেটা সেন্ড করবে না
      }

      if (!sendMessage(AppConfig.orderConfirmSocketId, jsonRequest)) {
        await _showOrderAlert(
          "Connection Failed",
          "Unable to send status request. Please try again.",
        );
        return;
      }
      printLog('✅ Order status change request sent successfully.');

      // 🔄 UI Update
      currentTabIndexPortfolio = 1;
      update([AppConstants.orderList, 'portfolio_tab']);
    } catch (e) {
      printLog('❌ WebSocket connection failed: $e');
      Get.snackbar(
        "Request Failed",
        "Failed to send status change request. Please try again.",
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    }
  }

  // Change instrument filter and refresh UI
  void changeInstrument(String instrument) {
    selectedInstrument = instrument;
    // Ekhane obossoi orderList tag diye update dite hobe, taholei list re-render hobe
    update([AppConstants.orderList]);
  }
}
