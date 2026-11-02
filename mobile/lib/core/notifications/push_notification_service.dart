import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../logging/app_logger.dart';

class PushNotificationService {
  PushNotificationService({
    required Dio dio,
    FirebaseMessaging? messaging,
    FlutterLocalNotificationsPlugin? localNotifications,
  })  : _dio = dio,
        _messagingOverride = messaging,
        _localNotifications =
            localNotifications ?? FlutterLocalNotificationsPlugin();

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'recurring_reminders',
    'Nhắc nhở chi tiêu định kỳ',
    description: 'Thông báo khi một khoản chi định kỳ cần xác nhận',
    importance: Importance.high,
  );

  final Dio _dio;
  final FirebaseMessaging? _messagingOverride;
  final FlutterLocalNotificationsPlugin _localNotifications;
  StreamSubscription<String>? _tokenRefreshSubscription;
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  bool _started = false;

  FirebaseMessaging get _messaging =>
      _messagingOverride ?? FirebaseMessaging.instance;

  Future<void> start() async {
    if (_started || kIsWeb) return;

    final settings = await _messaging.requestPermission(
        alert: true, badge: true, sound: true);
    if (settings.authorizationStatus != AuthorizationStatus.authorized &&
        settings.authorizationStatus != AuthorizationStatus.provisional) {
      return;
    }

    await _initializeLocalNotifications();
    await _messaging.setForegroundNotificationPresentationOptions(
        alert: false, badge: false, sound: false);
    _foregroundSubscription = FirebaseMessaging.onMessage.listen(
      _showForegroundNotification,
      onError: (Object error, StackTrace stackTrace) {
        AppLogger.error(
          'Nhận push notification khi ứng dụng đang mở thất bại',
          context: 'PushNotificationService',
          error: error,
          stackTrace: stackTrace,
        );
      },
    );
    _tokenRefreshSubscription = _messaging.onTokenRefresh.listen(
      _registerToken,
      onError: (Object error, StackTrace stackTrace) {
        AppLogger.error(
          'Cập nhật token FCM thất bại',
          context: 'PushNotificationService',
          error: error,
          stackTrace: stackTrace,
        );
      },
    );
    _started = true;

    final token = await _messaging.getToken();
    if (token != null) await _registerToken(token);
  }

  Future<void> unregisterAllDevices() async {
    await _tokenRefreshSubscription?.cancel();
    await _foregroundSubscription?.cancel();
    _tokenRefreshSubscription = null;
    _foregroundSubscription = null;
    _started = false;

    try {
      await _dio.delete<void>('/users/me/push-tokens');
    } on DioException catch (error, stackTrace) {
      AppLogger.error(
        'Gỡ đăng ký thiết bị nhận thông báo thất bại',
        context: 'PushNotificationService',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> dispose() async {
    await _tokenRefreshSubscription?.cancel();
    await _foregroundSubscription?.cancel();
  }

  Future<void> _registerToken(String token) async {
    try {
      await _dio.post<void>(
        '/users/me/push-tokens',
        data: {'token': token, 'platform': _platform},
      );
    } on DioException catch (error, stackTrace) {
      AppLogger.error(
        'Đăng ký token FCM thất bại',
        context: 'PushNotificationService',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _initializeLocalNotifications() async {
    await _localNotifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;

    await _localNotifications.show(
      id: (message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch)
          .abs(),
      title: notification.title,
      body: notification.body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'recurring_reminders',
          'Nhắc nhở chi tiêu định kỳ',
          channelDescription:
              'Thông báo khi một khoản chi định kỳ cần xác nhận',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      payload: message.data['recurringRunId'],
    );
  }

  String get _platform {
    if (kIsWeb) return 'WEB';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'ANDROID',
      TargetPlatform.iOS => 'IOS',
      _ => 'WEB',
    };
  }
}
