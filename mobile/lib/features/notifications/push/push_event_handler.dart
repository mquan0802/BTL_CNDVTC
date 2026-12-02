import '../../../core/logging/app_logger.dart';
import '../../../core/router/app_router.dart';
import '../data/notifications_api.dart';
import '../domain/notification_models.dart';
import 'push_messaging_client.dart';

/// Xử lý hai loại sự kiện push. Thuần logic — mọi thứ đụng tới UI đi qua các hàm được truyền vào.
class PushEventHandler {
  PushEventHandler({
    required NotificationsApi api,
    required void Function(String route) navigate,
    required void Function(PushMessage message, String? route) showBanner,
    required void Function() refresh,
  })  : _api = api,
        _navigate = navigate,
        _showBanner = showBanner,
        _refresh = refresh;

  final NotificationsApi _api;
  final void Function(String route) _navigate;
  final void Function(PushMessage message, String? route) _showBanner;
  final void Function() _refresh;

  /// Người dùng bấm vào thông báo trên khay → đó là bấm vào MỘT thông báo cụ thể → đã đọc (spec Mục 12).
  /// Không có màn đích thì mở hộp thư, để cú bấm không rơi vào khoảng không.
  /// Mở màn NGAY, không chờ đánh dấu đã đọc: mạng chậm/mất thì người dùng không phải nhìn màn cũ cả chục giây.
  /// Huy hiệu làm mới sau khi đánh dấu xong (thành công hay lỗi) để đếm đúng.
  Future<void> handleOpened(PushMessage message) async {
    _navigate(routeForNotification(message.data) ?? AppRoute.notifications);
    final id = message.data['notificationId'];
    if (id != null && id.isNotEmpty) {
      try {
        await _api.markRead(id);
      } catch (error, stackTrace) {
        AppLogger.error('Đánh dấu đã đọc thất bại', context: 'PushEventHandler', error: error, stackTrace: stackTrace);
      }
    }
    _refresh();
  }

  /// App đang mở thì hệ điều hành không hiện lên khay → hiện banner trong app. KHÔNG đánh dấu đã đọc:
  /// thấy banner lướt qua không phải là đã xử lý.
  void handleForeground(PushMessage message) {
    _refresh();
    _showBanner(message, routeForNotification(message.data));
  }
}
