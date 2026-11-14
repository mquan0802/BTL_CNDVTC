import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_service.dart';
import '../data/notifications_api.dart';

/// Số thông báo chưa đọc cho huy hiệu chuông. Ai làm đổi số này (đọc, đọc tất cả, push mới tới) thì
/// `ref.invalidate(unreadCountProvider)`. Lỗi (mất mạng) thì chuông chỉ không có huy hiệu.
final unreadCountProvider = FutureProvider<int>((ref) {
  ref.watch(authStatusProvider); // đổi tài khoản thì đếm lại, không giữ số của tài khoản cũ
  return ref.watch(notificationsApiProvider).unreadCount();
});
