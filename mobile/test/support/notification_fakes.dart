import 'dart:async';

import 'package:group_expense/features/notifications/data/notifications_api.dart';
import 'package:group_expense/features/notifications/domain/notification_models.dart';
import 'package:group_expense/features/notifications/push/push_messaging_client.dart';

/// Một thông báo cho test. [read] = đã đọc.
AppNotification notification(
  String id, {
  bool read = false,
  String type = 'EXPENSE_CREATED',
  Map<String, String> data = const {},
  DateTime? createdAt,
}) {
  final at = createdAt ?? DateTime(2026, 11, 4, 9);
  return AppNotification(
    id: id,
    type: type,
    title: 'Tiêu đề $id',
    body: 'Nội dung $id',
    data: data,
    readAt: read ? at : null,
    createdAt: at,
  );
}

/// API giả: cấu hình kết quả bằng các trường công khai, đọc lại các lệnh đã gọi để kiểm.
class FakeNotificationsApi implements NotificationsApi {
  /// Trang trả về theo cursor; `null` là trang đầu.
  Map<String?, NotificationPage> pagesByCursor = {null: const NotificationPage(items: [], nextCursor: null)};
  int unread = 0;
  NotificationSettings settings = const NotificationSettings(channels: [], items: []);
  BroadcastResult broadcastResult = const BroadcastResult(inbox: 0, push: 0);

  /// Khác null thì MỌI lệnh ghi ném lỗi này.
  Object? failWith;

  final listCursors = <String?>[];
  int unreadCountCalls = 0;
  final markedRead = <String>[];
  int markAllReadCalls = 0;
  final updatedSettings = <NotificationSettingItem>[];
  final registeredTokens = <(String, String)>[];
  final unregisteredTokens = <String>[];
  final broadcasts = <(String, String)>[];

  void _maybeFail() {
    final error = failWith;
    if (error != null) throw error;
  }

  @override
  Future<NotificationPage> list({String? cursor, int limit = 20}) async {
    listCursors.add(cursor);
    return pagesByCursor[cursor]!;
  }

  @override
  Future<int> unreadCount() async {
    unreadCountCalls++;
    return unread;
  }

  @override
  Future<void> markRead(String id) async {
    _maybeFail();
    markedRead.add(id);
  }

  @override
  Future<void> markAllRead() async {
    _maybeFail();
    markAllReadCalls++;
  }

  @override
  Future<NotificationSettings> getSettings() async => settings;

  @override
  Future<void> updateSetting(NotificationSettingItem item) async {
    _maybeFail();
    updatedSettings.add(item);
  }

  @override
  Future<void> registerDeviceToken({required String token, required String platform}) async {
    _maybeFail();
    registeredTokens.add((token, platform));
  }

  @override
  Future<void> unregisterDeviceToken(String token) async {
    _maybeFail();
    unregisteredTokens.add(token);
  }

  @override
  Future<BroadcastResult> broadcast({required String title, required String body}) async {
    _maybeFail();
    broadcasts.add((title, body));
    return broadcastResult;
  }
}

/// Firebase Messaging giả: đẩy sự kiện bằng các StreamController.
class FakePushClient implements PushMessagingClient {
  bool granted = true;
  String? token = 'tok-1';
  int permissionRequests = 0;
  int deleteTokenCalls = 0;
  Object? deleteTokenFailWith;
  PushMessage? initialMessage;
  final tokenRefresh = StreamController<String>.broadcast();
  final foreground = StreamController<PushMessage>.broadcast();
  final opened = StreamController<PushMessage>.broadcast();

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return granted;
  }

  @override
  Future<String?> getToken() async => token;

  @override
  Future<void> deleteToken() async {
    deleteTokenCalls++;
    final error = deleteTokenFailWith;
    if (error != null) throw error;
  }

  @override
  Stream<String> get onTokenRefresh => tokenRefresh.stream;

  @override
  Stream<PushMessage> get onForegroundMessage => foreground.stream;

  @override
  Stream<PushMessage> get onMessageOpenedApp => opened.stream;

  @override
  Future<PushMessage?> getInitialMessage() async => initialMessage;
}
