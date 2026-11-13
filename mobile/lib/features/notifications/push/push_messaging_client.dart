/// Một thông báo đẩy, đã tách khỏi kiểu của firebase_messaging để phần còn lại test được bằng bản giả.
class PushMessage {
  const PushMessage({this.title, this.body, this.data = const {}});

  final String? title;
  final String? body;

  /// `data` của gói tin FCM: `type`, `groupId`, `notificationId`… Luôn là chuỗi.
  final Map<String, String> data;
}

/// Lớp mỏng bọc firebase_messaging — chỉ những gì app thật sự dùng.
abstract class PushMessagingClient {
  /// `true` khi được phép hiện thông báo (Android 13+ hỏi người dùng).
  Future<bool> requestPermission();

  Future<String?> getToken();

  /// Vô hiệu hoá token hiện tại ngay trên máy — không cần phiên đăng nhập. Lần lấy token sau ra token mới.
  Future<void> deleteToken();

  Stream<String> get onTokenRefresh;

  /// Push tới khi app đang mở (hệ điều hành KHÔNG tự hiện lên khay).
  Stream<PushMessage> get onForegroundMessage;

  /// Người dùng bấm vào thông báo trên khay khi app đang chạy nền.
  Stream<PushMessage> get onMessageOpenedApp;

  /// Thông báo đã mở app từ trạng thái tắt hẳn (nếu có).
  Future<PushMessage?> getInitialMessage();
}
