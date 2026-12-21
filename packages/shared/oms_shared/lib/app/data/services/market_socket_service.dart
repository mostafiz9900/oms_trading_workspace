import 'dart:async';

import 'package:getxify/getxify.dart';

import '../models/response/market_model.dart';
import '../models/market_identifier.dart';
import '../../modules/top_share/controllers/top_share_controller.dart';

/// Market feed for the Top Stocks page.
///
/// It used to open its own connection to [AppConfig.marketUrl], so every
/// tick of the same feed was received and decoded twice and startup waited
/// for that socket. It now receives the ticks HomeController already decoded
/// (see [onMarketPayload]); the processing below is unchanged.
class MarketSocketService extends GetxService {
  final RxList<MarketModel> marketFeedList = <MarketModel>[].obs;
  final RxBool loadingMarketFeed = false.obs;
  final Map<MarketIdentifier, MarketModel> _marketMap = {};

  Timer? _listUpdateTimer;

  /// One decoded market message (same JSON object the socket delivered).
  void onMarketPayload(Map<String, dynamic> jsonResponse) {
    // Same parse as MarketModel.fromJson, which now only runs for a new
    // order book.
    final orderBook = marketIdentifierFromJson(jsonResponse['ob']);
    if (orderBook != null) {
      final updatedModel = _marketMap.update(
        orderBook,
        (existing) => existing.mergePartialUpdate(jsonResponse),
        ifAbsent: () => MarketModel.fromJson(jsonResponse),
      );

      if (Get.isRegistered<TopShareController>()) {
        Get.find<TopShareController>().updateSingleRowFromService(updatedModel);
      }

      // লিস্ট ফিল্টার করার ভারী কাজটা প্রতি সেকেন্ডে মাত্র ১ বার হবে।
      if (_listUpdateTimer == null || !_listUpdateTimer!.isActive) {
        _listUpdateTimer = Timer(const Duration(milliseconds: 1000), () {
          // final filtered = _marketMap.values
          //   ..where((m) => m.group == "PUBLIC" && m.board == "Main Board" || m.board == "Small Cap Board").toList();
          final filtered = _marketMap.values
              .where(
                (m) =>
                    (m.group == "PUBLIC" || m.group == "SPUBLIC") &&
                    (m.board == "Main Board" || m.board == "Small Cap Board"),
              )
              .toList();
          marketFeedList.assignAll(filtered);
        });
      }
    }
  }

  /// Drops every quote, e.g. before switching DSE/CSE (order book ids can be
  /// the same on both exchanges).
  void clear() {
    _listUpdateTimer?.cancel();
    _marketMap.clear();
    marketFeedList.clear();
  }

  // 🛡️ মেমোরি লিক ঠেকানোর জন্য GetxService এর ডিফল্ট onClose ব্যবহার করা হলো
  @override
  void onClose() {
    _listUpdateTimer?.cancel();
    super.onClose();
  }
}
