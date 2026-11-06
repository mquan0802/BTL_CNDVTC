import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/notifications_api.dart';

/// Số thông báo chưa đọc cho huy hiệu chuông. Ai làm đổi số này (đọc, đọc tất cả, push mới tới) thì
/// `ref.invalidate(unreadCountProvider)`. Lỗi (mất mạng) thì chuông chỉ không có huy hiệu.
final unreadCountProvider = FutureProvider<int>((ref) {
  return ref.watch(notificationsApiProvider).unreadCount();
});
