import 'dart:async';

import 'package:trading_core/trading_core.dart';

import '../../../core/utils/helpers/log_helper.dart';
import '../../../core/values/storage.dart';
import '../../../data/repositories/home_repository.dart';
import '../../../data/services/socket_db_service.dart';
import '../../../data/services/storage_service.dart';
import '../../portfolio/controllers/position_controller.dart';
import '../../../routes/app_routes.dart';
import '/app/core/utils/helpers/jwt_helper.dart';

import 'package:getxify/getxify.dart';

class TokenController extends GetxController {
  static const Duration _refreshBuffer = Duration(minutes: 2);
  static const int _maxTransientRetries = 2;
  static const List<Duration> _retryDelays = [
    Duration(seconds: 1),
    Duration(seconds: 2),
  ];
  Timer? _refreshTimer;
  Timer? _retryTimer;
  var remainingSeconds = 0.obs;
  bool _cleared = false;
  int _refreshGeneration = 0;

  /// Stops any scheduled or in-flight token refresh so it cannot write a new
  /// token back to storage after logout or idle timeout.
  void cancelRefresh() {
    _cleared = true;
    _refreshGeneration++;
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  void startTokenCountdown(String token) {
    printLog('startTokenCountdown');
    if (token.isEmpty) return;
    _cleared = false;
    _refreshGeneration++;

    final decodedToken = JwtToken.decode(token);
    if (decodedToken == null) {
      printLog('Invalid token payload');
      _clearSession();
      return;
    }
    final exp = decodedToken['exp'];
    if (exp is! int) {
      printLog('Invalid token expiry');
      _clearSession();
      return;
    }

    final expiry = DateTime.fromMillisecondsSinceEpoch(exp * 1000);
    final now = DateTime.now();
    remainingSeconds.value = expiry.difference(now).inSeconds.clamp(0, 1 << 31);
    printLog('expiry:: $expiry');
    if (!expiry.isAfter(now)) {
      printLog('Token already expired.');
      _clearSession();
      return;
    }

    final refreshTime = expiry.subtract(_refreshBuffer);
    final durationUntilRefresh = refreshTime.difference(now);
    _refreshTimer?.cancel();
    if (durationUntilRefresh.isNegative) {
      printLog('Token already expired or near expiry. Refresh now.');
      refreshToken();
      return;
    }

    _refreshTimer = Timer(durationUntilRefresh, () {
      printLog('Refreshing token before expiry...');
      refreshToken();
    });

    printLog('Scheduled refresh in: ${durationUntilRefresh.inSeconds} seconds');
  }

  Future<void> refreshToken({int retryAttempt = 0}) async {
    if (_cleared || isClosed) return;
    final generation = _refreshGeneration;
    final storedRefreshToken = await StorageService.read(
      StorageConstants.refreshToken,
    );
    final oldAccessToken = await StorageService.read(StorageConstants.token);
    bool isValid = await JWTHelper.isValidToken(oldAccessToken);
    printLog('isValid  ::: $isValid');
    if (_cleared || isClosed || generation != _refreshGeneration) return;
    final refreshTokenValue = storedRefreshToken?.toString();
    if (refreshTokenValue == null || refreshTokenValue.isEmpty) {
      _clearSession();
      return;
    }
    try {
      final response = await Get.find<HomeRepository>().refreshTokenIfNeeded(
        refreshTokenValue,
      );
      // If logout or idle timeout ran while the refresh request was in flight,
      // abort so we never write a fresh token back into secure storage.
      if (_cleared ||
          isClosed ||
          generation != _refreshGeneration ||
          StorageService.readSync<String>(StorageConstants.token) == null) {
        return;
      }
      printLog('response success:: ${response?.success}');
      if (response?.success == true && response?.data != null) {
        StorageService.remove(StorageConstants.token);
        StorageService.remove(StorageConstants.refreshToken);
        final newAccessToken = response?.data['access'];
        final newRefreshToken = response?.data['refresh'];
        if (newAccessToken == null || newRefreshToken == null) {
          _clearSession();
          return;
        }
        await StorageService.save(StorageConstants.token, newAccessToken);
        await StorageService.save(
          StorageConstants.refreshToken,
          newRefreshToken,
        );
        if (_cleared || isClosed || generation != _refreshGeneration) {
          StorageService.remove(StorageConstants.token);
          StorageService.remove(StorageConstants.refreshToken);
          await StorageService.flushSecureQueue();
          return;
        }
        var accessToken = await StorageService.read(StorageConstants.token);
        final isExpired = JWTHelper.isTokenExpired(accessToken);
        printLog('isExpired:::::::::::::: $isExpired');
        if (accessToken is String && accessToken.isNotEmpty) {
          // Ensure authenticated sockets (order/cash/position) pick up the
          // rotated JWT instead of reconnecting with the expired token.
          if (Get.isRegistered<WebSocketService>()) {
            Get.find<WebSocketService>().reconnectAuthenticatedSockets();
          }
          startTokenCountdown(accessToken);
        } else {
          _clearSession();
        }
      } else {
        _clearSession();
      }
    } catch (e) {
      if (_cleared || isClosed || generation != _refreshGeneration) return;
      printLog('Refresh token failed (attempt ${retryAttempt + 1}): $e');
      if (retryAttempt < _maxTransientRetries) {
        final delay = _retryDelays[retryAttempt];
        _retryTimer?.cancel();
        _retryTimer = Timer(delay, () {
          if (_cleared || isClosed || generation != _refreshGeneration) return;
          unawaited(refreshToken(retryAttempt: retryAttempt + 1));
        });
        return;
      }
      _clearSession();
    }
  }

  void _clearSession() {
    cancelRefresh();
    if (Get.isRegistered<PositionController>()) {
      Get.find<PositionController>().closeWebSocket();
    }
    if (Get.isRegistered<WebSocketService>()) {
      Get.find<WebSocketService>().disconnectAll();
    }
    StorageService.remove(StorageConstants.token);
    StorageService.remove(StorageConstants.refreshToken);
    StorageService.remove(StorageConstants.userInfo);
    unawaited(StorageService.flushSecureQueue());
    if (Get.isRegistered<TokenController>()) {
      Get.delete<TokenController>();
    }
    Get.offAllNamed(Routes.LOGIN);
  }

  @override
  void onClose() {
    cancelRefresh();
    super.onClose();
  }
}
