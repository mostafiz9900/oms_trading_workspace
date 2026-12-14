import 'package:getxify/getxify.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/values/app_config.dart';
import '../../../core/values/storage.dart';
import '../../../data/models/response/order_summary_model.dart';
import '../../../data/models/response/user_profile.dart';
import '../../../data/services/socket_db_service.dart';
import '../../../data/services/storage_service.dart';
import '../../home/controllers/home_controller.dart';
import '../../../core/utils/helpers/log_helper.dart';

class OrderSummaryController extends GetxController {
  final String _socketId = 'order_summary_socket';
  HomeController _homeController = Get.find<HomeController>();

  /// Follows the live HomeController: logout deletes it and login puts a new
  /// one, while this controller can outlive it.
  HomeController get homeController =>
      _homeController = HomeController.live ?? _homeController;

  // 🚀 States for Clean UI Management
  bool isLoading = true;
  bool hasError = false;
  String errorMessage = '';
  OrderSummaryData? orderSummaryData;

  @override
  void onInit() {
    super.onInit();
    _connectToOrderSummarySocket();
  }

  @override
  void onClose() {
    WebSocketService.instance.disconnect(_socketId);
    super.onClose();
  }

  Future<void> _connectToOrderSummarySocket() async {
    try {
      _setLoadingState();

      // 🚀 ডাইনামিক টোকেন এবং ইনভেস্টর কোড রিড করা
      String token = await StorageService.read(StorageConstants.token) ?? '';
      final code = summaryCodeFor(homeController.userInfo.userDetail);

      // TEMP (testing only, do not commit): full token. printLog masks JWTs,
      // so debugPrint; kDebugMode keeps it out of release builds.
      if (kDebugMode) {
        debugPrint('order summary token: $token');
        debugPrint('order summary code: $code');
      }

      if (token.isEmpty || code == null) {
        _setErrorState("Authentication failed. Please login again.");
        return;
      }

      // সকেট কনফ্লিক্ট এড়াতে ইউনিক ID
      String individualId = const Uuid().v4();
      String url =
          "${AppConfig.socketBaseUrl}order_summary/$code/all/?token=$token&individual_id=$individualId";
      printLog('order summary socket url: $url');

      await WebSocketService.instance.connect(
        socketId: _socketId,
        url: url,
        onConnected: () => printLog("✅ Order Summary Socket Connected"),
        onDisconnected: () {
          printLog("❌ Order Summary Socket Disconnected");
          _setErrorState("Connection lost. Trying to reconnect...");
        },
        onError: (error) {
          printLog("🚨 Order Summary Error: $error");
          _setErrorState("Failed to connect to the live server.");
        },
        onMessage: _parseSocketData,
      );
    } catch (e) {
      _setErrorState("Something went wrong. Please try again.");
    }
  }

  /// Code in the order-summary socket path. An investor login (has an
  /// investor code) gets its own summary; a trader login (no investor code)
  /// gets its trader code, whose summary lists all of its clients
  /// (`order_summary/BENTRDR001/all/` on UAT, 2026-12-06). Investors also
  /// carry their dealer's trader code, so the investor code must win, or an
  /// investor would see every client of that trader. Null = neither.
  static String? summaryCodeFor(UserDetail? detail) {
    final investorCode = detail?.investorCode?.trim() ?? '';
    if (investorCode.isNotEmpty) return investorCode;
    final traderCode = detail?.traderCode?.trim() ?? '';
    return traderCode.isEmpty ? null : traderCode;
  }

  void _parseSocketData(String message) {
    try {
      final model = orderSummaryModelFromJson(message);
      if (model.data != null) {
        orderSummaryData = model.data;
        hasError = false;
        errorMessage = '';
      }
      isLoading = false;
      update();
    } catch (e) {
      printLog("JSON Parsing Error: $e");
    }
  }

  void refreshData() {
    _setLoadingState();
    WebSocketService.instance.forceReconnect(_socketId);
  }

  // --- Helper Methods ---
  void _setLoadingState() {
    isLoading = true;
    hasError = false;
    update();
  }

  void _setErrorState(String msg) {
    isLoading = false;
    hasError = true;
    errorMessage = msg;
    update();
  }
}
