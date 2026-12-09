part of '../home_controller.dart';

/// Time & sales and instrument news for time_sales_tab_widget.
mixin TimeSalesMixin on HomeState {
  void toggleTimeSalesChart() {
    isShowTimeSalesChart = !isShowTimeSalesChart;
    update(['timeAndSales']); // UI আপডেট করার জন্য
  }

  static const int _maxTimeSalesEntries = 2500;

  @override
  void _handleNewsTimeSalesMessage(String message) {
    // Process news and time sales
    try {
      final jsonResponse = jsonDecode(message);
      final messageType = jsonResponse['tp'];
      final data = jsonResponse['d'];

      if (messageType == 'tsm') {
        if (data is List) {
          var timeAndSalesData = timeAndSalesModelFromMap(data);
          timeAndSales.clear();
          timeAndSales.addAll(
            timeAndSalesData.length > _maxTimeSalesEntries
                ? timeAndSalesData.sublist(0, _maxTimeSalesEntries)
                : timeAndSalesData,
          );
          // A new snapshot (e.g. another instrument) is shown at once.
          _timeSalesThrottle.reset();
          update(['timeAndSales']);
        } else if (data is Map<String, dynamic>) {
          timeAndSales.insert(0, TimeAndSalesModel.fromMap(data));
          if (timeAndSales.length > _maxTimeSalesEntries) {
            timeAndSales.removeRange(_maxTimeSalesEntries, timeAndSales.length);
          }
          // Each trade rebuilt the tape and up to five charts; redraw at most
          // every 500 ms (like the market list), ending on the latest trade.
          _timeSalesThrottle.run(() {
            if (!isClosed) update(['timeAndSales']);
          });
        } else {
          update(['timeAndSales']);
        }
      } else if (messageType == 'tsb') {
        if (data is List) {
          var timeAndSalesData = data
              .map((e) => TimeAndSalesModel.fromMap(e))
              .toList();
          timeAndSalesHistory.clear();
          timeAndSalesHistory.addAll(
            timeAndSalesData.length > _maxTimeSalesEntries
                ? timeAndSalesData.sublist(0, _maxTimeSalesEntries)
                : timeAndSalesData,
          );
        } else if (data is Map<String, dynamic>) {
          timeAndSalesHistory.insert(0, TimeAndSalesModel.fromMap(data));
          if (timeAndSalesHistory.length > _maxTimeSalesEntries) {
            timeAndSalesHistory.removeRange(
              _maxTimeSalesEntries,
              timeAndSalesHistory.length,
            );
          }
        } else {
          timeAndSalesHistory.clear();
        }
        update([
          'timeAndSalesHistory',
        ]); // Add this if you have a widget using this data
      } else if (messageType == 'news') {
        if (data is List) {
          var allNews = newsModelFromMap(data);
          news.clear();
          news.addAll(allNews);
        } else if (data is Map<String, dynamic>) {
          news.insert(0, NewsModel.fromMap(data));
          //condition order book id jodi match kore tobe add hboe
        } else {
          news.clear();
        }
        update(['news']); // Add this if you have a widget using news data
      } else if (messageType == 'news_hist') {
        debugLog(() => "newsSingleItem: $data");
        if (data is List) {
          var allNews = newsModelFromMap(data);
          newsSingleItem.clear();
          newsSingleItem.addAll(allNews);
        } else if (data is Map<String, dynamic>) {
          newsSingleItem.insert(0, NewsModel.fromMap(data));
        } else {
          newsSingleItem.clear();
        }
        update([
          'newsSingleItem',
        ]); // Add this if you have a widget using this data
      }
    } catch (e) {
      debugLog(() => '❌ Error parsing Time & Sales data: $e');
    }
  }

  // Your existing subscribe methods (updated for WebSocketService)
  /// To the time & sales feed of the shown exchange (CSE has its own socket
  /// in CseMarketService; DSE as before).
  @override
  void subscribeTimeAndSales(String tp, String tid, String ob) {
    if (CseMarketService.isShown) {
      Get.find<CseMarketService>().subscribeTimeSales(tp, tid, ob);
      return;
    }
    final body = jsonEncode({
      "ac": "subscribe",
      "tp": tp,
      "tid": int.parse(tid),
      "ob": marketIdentifierFromJson(ob),
    });
    _webSocketService.sendMessage(AppConfig.newsTimeSalesSocketId, body);
    debugLog(() => "Time & Sales Sent subscribe: $body");
  }

  void subscribeTimeAndSalesNews(String tp, String tid) {
    final body = jsonEncode({
      "ac": "subscribe",
      "tp": tp,
      "tid": int.parse(tid),
    });
    printLog("Time & Sales Sent subscribe news: $body");
    _webSocketService.sendMessage(AppConfig.newsTimeSalesSocketId, body);
  }
}
