import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../core/utils/helpers/log_helper.dart';
import '../../core/values/app_config.dart';

class LocalNotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;
  static String? _pendingTapPayload;

  /// Optional tap callback registered by app features (e.g. Target Alerts)
  /// to navigate when the user taps an OS notification in the tray.
  static void Function(String payload)? _onTapPayload;

  static void Function(String payload)? get onTapPayload => _onTapPayload;

  static set onTapPayload(void Function(String payload)? handler) {
    _onTapPayload = handler;
    final pending = _pendingTapPayload;
    if (handler != null && pending != null && pending.isNotEmpty) {
      _pendingTapPayload = null;
      handler(pending);
    }
  }

  static String get _defaultChannelId => '${AppConfig.houseId}_channel';

  static String get _targetAlertsChannelId =>
      '${AppConfig.houseId}_target_alerts_v1';

  static const DarwinNotificationDetails _iosForegroundDetails =
      DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        presentBanner: true,
        presentList: true,
      );

  static Future<void>? _initializing;

  /// Safe to call from several places at once (startup runs it in the
  /// background while a notification may already be shown): they all share
  /// one setup; a failed setup is tried again on the next call.
  static Future<void> initialize() {
    if (_initialized) return Future.value();
    return _initializing ??= _initialize().whenComplete(
      () => _initializing = null,
    );
  }

  static Future<void> _initialize() async {
    if (_initialized) return;

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        );

    const InitializationSettings settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _notifications.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );
    _initialized = true;

    // Create high-priority Android channels up front so Android 8+ never
    // silently downgrades heads-up banners or sound.
    await _ensureAndroidChannels();

    // Request runtime permission on Android 13+ / iOS.
    await requestPermission();

    // Capture cold-start tap payload if the app was launched from a notification.
    try {
      final launchDetails = await _notifications
          .getNotificationAppLaunchDetails();
      final payload = launchDetails?.notificationResponse?.payload;
      if (launchDetails?.didNotificationLaunchApp == true &&
          payload != null &&
          payload.isNotEmpty) {
        _dispatchTapPayload(payload);
      }
    } catch (e) {
      printLog('Notification launch details skipped: $e');
    }
  }

  static Future<void> _ensureAndroidChannels() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final androidPlugin = _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidPlugin == null) return;

      await androidPlugin.createNotificationChannel(
        AndroidNotificationChannel(
          _defaultChannelId,
          '${AppConfig.houseName} Notifications',
          description: 'Notification channel for ${AppConfig.houseName} app',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );
      await androidPlugin.createNotificationChannel(
        AndroidNotificationChannel(
          _targetAlertsChannelId,
          'Price Target Alerts',
          description:
              'Instant Buy Zone and Target Sell alerts for favourite stocks',
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
          showBadge: true,
        ),
      );
    } catch (e) {
      printLog('Android channel creation skipped: $e');
    }
  }

  /// Checks whether OS notifications are currently allowed for this app.
  static Future<bool> areNotificationsEnabled() async {
    if (kIsWeb) return false;
    try {
      if (Platform.isAndroid) {
        final androidPlugin = _notifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final enabled = await androidPlugin?.areNotificationsEnabled();
        return enabled ?? true;
      }
      if (Platform.isIOS) {
        final iosPlugin = _notifications
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final status = await iosPlugin?.checkPermissions();
        return status?.isEnabled ?? true;
      }
    } catch (e) {
      printLog('Notification status check skipped: $e');
    }
    return true;
  }

  /// Requests OS notification permission on Android 13+ or iOS.
  /// Returns `true` if notifications are enabled after the request.
  static Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    try {
      if (Platform.isAndroid) {
        final androidPlugin = _notifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final granted = await androidPlugin?.requestNotificationsPermission();
        if (granted != null) return granted;
        return await areNotificationsEnabled();
      }
      if (Platform.isIOS) {
        final iosPlugin = _notifications
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final granted = await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        if (granted != null) return granted;
        return await areNotificationsEnabled();
      }
    } catch (e) {
      printLog('Notification permission request skipped: $e');
    }
    return false;
  }

  /// Ensures notifications are enabled, prompting once if currently disabled.
  static Future<bool> ensurePermissionGranted() async {
    if (await areNotificationsEnabled()) return true;
    return requestPermission();
  }

  /// Opens the device's OS notification settings screen for this app.
  static Future<bool> openNotificationSettings() async {
    if (kIsWeb) return false;
    try {
      if (Platform.isAndroid) {
        final androidPlugin = _notifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        return (await androidPlugin?.openAppNotificationSettings()) ?? false;
      }
      if (Platform.isIOS) {
        final iosPlugin = _notifications
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        return (await iosPlugin?.openAppNotificationSettings()) ?? false;
      }
    } catch (e) {
      printLog('Open notification settings skipped: $e');
    }
    return false;
  }

  static void _onNotificationTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null && payload.isNotEmpty) {
      printLog('Notification tapped with payload: $payload');
      _dispatchTapPayload(payload);
    }
  }

  static void _dispatchTapPayload(String payload) {
    final handler = _onTapPayload;
    if (handler != null) {
      handler(payload);
    } else {
      _pendingTapPayload = payload;
    }
  }

  static Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_initialized) {
      await initialize();
    }
    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          _defaultChannelId,
          '${AppConfig.houseName} Notifications',
          channelDescription:
              'Notification channel for ${AppConfig.houseName} app',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          ticker: title,
          styleInformation: BigTextStyleInformation(body),
        );

    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: _iosForegroundDetails,
    );

    await _notifications.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// High-priority heads-up notification channel specifically for live price
  /// target triggers (Buy Zone / Target Sell).
  static Future<void> showTargetAlertNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_initialized) {
      await initialize();
    }
    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          _targetAlertsChannelId,
          'Price Target Alerts',
          channelDescription:
              'Instant Buy Zone and Target Sell alerts for favourite stocks',
          importance: Importance.max,
          priority: Priority.max,
          playSound: true,
          enableVibration: true,
          ticker: title,
          visibility: NotificationVisibility.private,
          styleInformation: BigTextStyleInformation(body),
        );

    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: _iosForegroundDetails,
    );

    await _notifications.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }

  static Future<void> showBigImageNotification({
    required int id,
    required String title,
    required String body,
    required String imageUrl,
    String? payload,
  }) async {
    if (!_initialized) {
      await initialize();
    }
    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          '${AppConfig.houseId}_image_channel',
          '${AppConfig.houseName} Image Notifications',
          channelDescription: 'Notification channel for images',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
        );

    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: _iosForegroundDetails,
    );

    await _notifications.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }
}
