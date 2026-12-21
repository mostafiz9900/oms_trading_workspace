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
  int _sessionGeneration = 0;

  @override
  void onInit() {
    super.onInit();
    _connectToOrderSummarySocket();
  }

  /// Logout / account switch: disconnect socket and drop the previous
  /// account's order summary so the next account starts clean.
  void clearForLogout() {
    _sessionGeneration++;
    orderSummaryData = null;
    isLoading = false;
    hasError = false;
    errorMessage = '';
    if (Get.isRegistered<WebSocketService>()) {
      WebSocketService.instance.disconnect(_socketId);
    }
    update();
  }

  @override
  void onClose() {
    _sessionGeneration++;
    if (Get.isRegistered<WebSocketService>()) {
      WebSocketService.instance.disconnect(_socketId);
    }
    super.onClose();
  }

  Future<void> _connectToOrderSummarySocket() async {
    final gen = _sessionGeneration;
    try {
      _setLoadingState();

      // 🚀 ডাইনামিক টোকেন এবং ইনভেস্টর কোড রিড করা
      String token = await StorageService.read(StorageConstants.token) ?? '';
      if (isClosed || gen != _sessionGeneration) return;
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
        urlBuilder: () async {
          if (isClosed || gen != _sessionGeneration) return null;
          final freshToken = await StorageService.read(StorageConstants.token);
          if (freshToken == null || freshToken.toString().isEmpty) return null;
          final activeCode = summaryCodeFor(homeController.userInfo.userDetail);
          if (activeCode == null || activeCode != code) return null;
          return "${AppConfig.socketBaseUrl}order_summary/$activeCode/all/?token=$freshToken&individual_id=$individualId";
        },
        onConnected: () => printLog("✅ Order Summary Socket Connected"),
        onDisconnected: () {
          if (isClosed || gen != _sessionGeneration) return;
          printLog("❌ Order Summary Socket Disconnected");
          _setErrorState("Connection lost. Trying to reconnect...");
        },
        onError: (error) {
          if (isClosed || gen != _sessionGeneration) return;
          printLog("🚨 Order Summary Error: $error");
          _setErrorState("Failed to connect to the live server.");
        },
        onMessage: (message) {
          if (isClosed || gen != _sessionGeneration) return;
          _parseSocketData(message);
        },
      );
    } catch (e) {
      if (isClosed || gen != _sessionGeneration) return;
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
