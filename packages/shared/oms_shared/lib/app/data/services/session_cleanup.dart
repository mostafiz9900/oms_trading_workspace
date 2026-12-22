import 'dart:async';

import 'package:getxify/getxify.dart';

import '../../../bootstrap.dart' show providerContainer;
import '../../core/values/app_config.dart';
import '../../core/values/session_timeout_config.dart';
import '../../core/values/storage.dart';
import '../../modules/auth/controllers/biometric_controller.dart';
import '../../modules/auth/controllers/password_reset_controller.dart';
import '../../modules/auth/controllers/token_controller.dart';
import '../../modules/home/controllers/home_controller.dart';
import '../../modules/limit_request/controllers/limit_request_controller.dart';
import '../../modules/orders/controllers/order_summary_controller.dart';
import '../../modules/portfolio/controllers/position_controller.dart';
import '../../modules/watchlist/controllers/watchlist_controller.dart';
import '../../modules/watchlist/data/fav_target_alert_service.dart';
import '../../modules/watchlist/data/fav_target_note_store.dart';
import '../../modules/withdrawal_request/controllers/withdrawal_request_controller.dart';
import 'cse_market_service.dart';
import 'order_summary_pdf_export.dart';
import 'recent_search_service.dart';
import 'socket_db_service.dart';
import 'storage_service.dart';

/// Single source of truth for clearing user-scoped memory, WebSockets,
/// controllers, Riverpod caches, and persisted session storage whenever a user
/// logs out, times out, changes password, enters guest mode, or switches to
/// another account.
abstract final class SessionCleanup {
  static const String positionSocketId = 'position_socket';
  static const String orderSummarySocketId = 'order_summary_socket';

  static bool _isLive<T>({String? tag}) =>
      Get.isRegistered<T>(tag: tag) && !Get.isPrepared<T>(tag: tag);

  /// Disconnects every authenticated (account-scoped) WebSocket immediately so
  /// no stale message from the previous user can arrive after logout or login.
  static void disconnectAuthenticatedSockets() {
    if (!_isLive<WebSocketService>()) return;
    final ws = Get.find<WebSocketService>();
    ws.disconnect(AppConfig.orderConfirmSocketId);
    ws.disconnect(AppConfig.userBalanceSocketId);
    ws.disconnect(positionSocketId);
    ws.disconnect(orderSummarySocketId);
  }

  /// Clears all persisted session keys, disconnects authenticated sockets,
  /// wipes in-memory user state on active controllers, and invalidates cached
  /// user providers. Safe to call from any logout / expiry / password-reset
  /// flow, even while the outgoing `HomeView` is still animating off-screen.
  static Future<void> clearSession({bool disconnectAllSockets = false}) async {
    if (_isLive<TokenController>()) {
      Get.find<TokenController>().cancelRefresh();
    }
    if (_isLive<BiometricController>(tag: 'biometric_Con')) {
      Get.find<BiometricController>(
        tag: 'biometric_Con',
      ).clearSensitiveConfirm();
    }
    if (_isLive<BiometricController>()) {
      Get.find<BiometricController>().clearSensitiveConfirm();
    }

    // Remove session tokens & profile first so any concurrent socket/HTTP
    // callback immediately sees a signed-out state.
    StorageService.remove(StorageConstants.token);
    StorageService.remove(StorageConstants.refreshToken);
    StorageService.remove(StorageConstants.userInfo);
    StorageService.remove(StorageConstants.orderBookId);
    StorageService.remove('${StorageConstants.orderBookId}_cse');
    StorageService.remove(StorageConstants.selectedQuoteOrderBookDse);
    StorageService.remove(StorageConstants.selectedQuoteOrderBookCse);
    StorageService.remove(SessionTimeoutConfig.backgroundedAtStorageKey);

    // Wipe in-memory user data on live controllers before route replacement so
    // the outgoing screen never flashes stale account data and no timer/socket
    // belonging to the previous user can fire again.
    HomeController.live?.clearUserSessionState();
    if (_isLive<PositionController>()) {
      Get.find<PositionController>().clearForLogout();
    }
    if (_isLive<OrderSummaryController>()) {
      Get.find<OrderSummaryController>().clearForLogout();
    }
    if (_isLive<WatchListController>()) {
      Get.find<WatchListController>().clearForLogout();
    }

    if (disconnectAllSockets) {
      if (_isLive<CseMarketService>()) {
        Get.find<CseMarketService>().suspend();
      }
      if (_isLive<WebSocketService>()) {
        Get.find<WebSocketService>().disconnectAll();
      }
    } else {
      disconnectAuthenticatedSockets();
    }

    if (Get.isRegistered<TokenController>()) {
      Get.delete<TokenController>();
    }

    providerContainer.invalidate(userInfoProvider);
    FavTargetNoteStore.onSessionChanged();
    FavTargetAlertService.onSessionChanged();
    if (_isLive<RecentSearchService>()) {
      Get.find<RecentSearchService>().onSessionChanged();
    }

    await StorageService.flushSecureQueue();
    unawaited(OrderSummaryPdfExport.cleanupTempExports());
  }

  /// Drops any out-of-binding user controllers and stale authenticated sockets
  /// right before navigating to a fresh [Routes.HOME] (after password login,
  /// biometric login, or "Skip & Continue" guest mode).
  ///
  /// Must be called after the new user's `token` and `userInfo` have been
  /// written to [StorageService] (or cleared for guest mode) and before
  /// `Get.offAllNamed(Routes.HOME)`.
  static void prepareForNewLogin() {
    disconnectAuthenticatedSockets();

    if (_isLive<PositionController>()) {
      Get.find<PositionController>().clearForLogout();
    }
    if (Get.isRegistered<PositionController>()) {
      Get.delete<PositionController>(force: true);
    }
    if (_isLive<OrderSummaryController>()) {
      Get.find<OrderSummaryController>().clearForLogout();
    }
    if (Get.isRegistered<OrderSummaryController>()) {
      Get.delete<OrderSummaryController>(force: true);
    }
    if (Get.isRegistered<LimitRequestController>()) {
      Get.delete<LimitRequestController>(force: true);
    }
    if (Get.isRegistered<WithdrawalRequestController>()) {
      Get.delete<WithdrawalRequestController>(force: true);
    }
    if (Get.isRegistered<PasswordResetController>()) {
      Get.delete<PasswordResetController>(force: true);
    }
    if (_isLive<WatchListController>()) {
      Get.find<WatchListController>().clearForLogout();
    }

    providerContainer.invalidate(userInfoProvider);
    FavTargetNoteStore.onSessionChanged();
    FavTargetAlertService.onSessionChanged();
    if (_isLive<RecentSearchService>()) {
      Get.find<RecentSearchService>().onSessionChanged();
    }
  }
}
