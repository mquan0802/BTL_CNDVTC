import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../domain/notification_models.dart';

/// Gọi API cổng thông báo (spec Mục 9.1, 9.2). Mọi phản hồi của backend bọc trong `{ data: ... }`.
class NotificationsApi {
  NotificationsApi({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<NotificationPage> list({String? cursor, int limit = 20}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/notifications',
      queryParameters: {'limit': limit, if (cursor != null) 'cursor': cursor},
    );
    final data = _data(response) as Map<String, dynamic>? ?? const <String, dynamic>{};
    final items = (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AppNotification.fromJson)
        .toList();
    return NotificationPage(items: items, nextCursor: data['nextCursor'] as String?);
  }

  Future<int> unreadCount() async {
    final data = _data(await _dio.get<Map<String, dynamic>>('/notifications/unread-count')) as Map<String, dynamic>?;
    return data?['count'] as int? ?? 0;
  }

  Future<void> markRead(String id) async {
    await _dio.post<void>('/notifications/$id/read');
  }

  Future<void> markAllRead() async {
    await _dio.post<void>('/notifications/read-all');
  }

  Future<NotificationSettings> getSettings() async {
    final data = _data(await _dio.get<Map<String, dynamic>>('/notification-settings')) as Map<String, dynamic>;
    return NotificationSettings.fromJson(data);
  }

  /// Gửi đúng một dòng: màn cài đặt đổi từng công tắc một.
  Future<void> updateSetting(NotificationSettingItem item) async {
    await _dio.put<void>('/notification-settings', data: {
      'items': [
        {'channelKey': item.channelKey, 'type': item.type, 'enabled': item.enabled},
      ],
    });
  }

  Future<void> registerDeviceToken({required String token, required String platform}) async {
    await _dio.post<void>('/device-tokens', data: {'token': token, 'platform': platform});
  }

  /// Token FCM có `:` — mã hoá để chắc chắn nằm gọn trong một đoạn đường dẫn.
  Future<void> unregisterDeviceToken(String token) async {
    await _dio.delete<void>('/device-tokens/${Uri.encodeComponent(token)}');
  }

  Future<BroadcastResult> broadcast({required String title, required String body}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/admin/notifications/broadcast',
      data: {'title': title, 'body': body},
    );
    final data = _data(response) as Map<String, dynamic>;
    return BroadcastResult(inbox: data['inbox'] as int, push: data['push'] as int);
  }

  Object? _data(Response<Map<String, dynamic>> response) => response.data?['data'];
}

final notificationsApiProvider = Provider<NotificationsApi>((ref) {
  return NotificationsApi(dio: ref.watch(dioProvider));
});
