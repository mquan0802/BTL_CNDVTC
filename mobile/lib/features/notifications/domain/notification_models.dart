import '../../../core/router/app_router.dart';

/// Một dòng trong hộp thư (spec cổng thông báo, Mục 6.4 — bảng `notifications`).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.data,
    required this.readAt,
    required this.createdAt,
  });

  final String id;
  final String type;
  final String title;
  final String body;

  /// Tham số deep link (`groupId`, `settlementId`, `expenseId`…). Luôn là chuỗi.
  final Map<String, String> data;
  final DateTime? readAt;
  final DateTime createdAt;

  bool get isRead => readAt != null;

  /// Bản đã đọc. Đã đọc từ trước thì giữ nguyên mốc cũ.
  AppNotification markedRead(DateTime at) => AppNotification(
        id: id,
        type: type,
        title: title,
        body: body,
        data: data,
        readAt: readAt ?? at,
        createdAt: createdAt,
      );

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final readAt = json['readAt'] as String?;
    return AppNotification(
      id: json['id'] as String,
      type: json['type'] as String,
      title: json['title'] as String,
      body: json['body'] as String,
      data: rawData.map((key, value) => MapEntry(key, '$value')),
      readAt: readAt == null ? null : DateTime.parse(readAt),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

class NotificationPage {
  const NotificationPage({required this.items, required this.nextCursor});

  final List<AppNotification> items;
  final String? nextCursor;
}

class NotificationChannelInfo {
  const NotificationChannelInfo({required this.key, required this.label});

  final String key;
  final String label;
}

/// Một công tắc (kênh, loại). `mandatory` = không tắt được (DEBT_REMINDER).
class NotificationSettingItem {
  const NotificationSettingItem({
    required this.channelKey,
    required this.type,
    required this.enabled,
    required this.mandatory,
  });

  final String channelKey;
  final String type;
  final bool enabled;
  final bool mandatory;

  NotificationSettingItem withEnabled(bool value) =>
      NotificationSettingItem(channelKey: channelKey, type: type, enabled: value, mandatory: mandatory);

  factory NotificationSettingItem.fromJson(Map<String, dynamic> json) => NotificationSettingItem(
        channelKey: json['channelKey'] as String,
        type: json['type'] as String,
        enabled: json['enabled'] as bool,
        mandatory: json['mandatory'] as bool? ?? false,
      );
}

class NotificationSettings {
  const NotificationSettings({required this.channels, required this.items});

  final List<NotificationChannelInfo> channels;
  final List<NotificationSettingItem> items;

  /// Bản mới với [item] thay cho dòng cùng (kênh, loại).
  NotificationSettings replacing(NotificationSettingItem item) => NotificationSettings(
        channels: channels,
        items: [
          for (final i in items)
            if (i.channelKey == item.channelKey && i.type == item.type) item else i,
        ],
      );

  factory NotificationSettings.fromJson(Map<String, dynamic> json) => NotificationSettings(
        channels: (json['channels'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map((c) => NotificationChannelInfo(key: c['key'] as String, label: c['label'] as String))
            .toList(),
        items: (json['items'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(NotificationSettingItem.fromJson)
            .toList(),
      );
}

/// Nhãn tiếng Việt cho từng loại — khớp danh mục ở backend `notification-type.constant.ts` (13 loại).
const notificationTypeLabels = <String, String>{
  'DEBT_REMINDER': 'Nhắc nợ',
  'SETTLEMENT_AWAITING_CONFIRMATION': 'Có người báo đã chuyển tiền cho bạn',
  'SETTLEMENT_CONFIRMED': 'Thanh toán được xác nhận',
  'SETTLEMENT_REJECTED': 'Thanh toán bị từ chối',
  'FRIEND_REQUEST': 'Lời mời kết bạn',
  'GROUP_MEMBER_ADDED': 'Được thêm vào nhóm',
  'GROUP_JOIN_REQUEST': 'Có người xin vào nhóm',
  'EXPENSE_CREATED': 'Khoản chi mới',
  'EXPENSE_PAID_BY_YOU': 'Có người ghi bạn đã trả tiền',
  'EXPENSE_UPDATED': 'Khoản chi được sửa',
  'RECURRING_EXPENSE_DUE': 'Chi tiêu định kỳ đến hạn',
  'RECURRING_RULE_PAUSED': 'Lịch định kỳ tạm dừng',
  'SYSTEM_ANNOUNCEMENT': 'Thông báo hệ thống',
};

/// Backend thêm loại mới trước khi app cập nhật thì vẫn hiện được — bằng chính mã loại.
String notificationTypeLabel(String type) => notificationTypeLabels[type] ?? type;

/// Màn mở khi bấm vào một thông báo; `null` = không có màn đích (thông báo hệ thống).
/// Thông báo khoản chi (có `expenseId`) mở nhóm rồi mở luôn bảng chi tiết khoản đó;
/// lời mời kết bạn và nhắc nợ xuyên nhóm mở tab Bạn bè.
String? routeForNotification(Map<String, String> data) {
  if (data['type'] == 'FRIEND_REQUEST' || data['friendId']?.isNotEmpty == true) return AppRoute.friends;
  final groupId = data['groupId'];
  if (groupId == null || groupId.isEmpty) return null;
  final expenseId = data['expenseId'];
  if (expenseId != null && expenseId.isNotEmpty) return '${AppRoute.groups}/$groupId?expenseId=$expenseId';
  return '${AppRoute.groups}/$groupId';
}
