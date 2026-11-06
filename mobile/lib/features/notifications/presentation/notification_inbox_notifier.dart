import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/notifications_api.dart';
import '../domain/notification_models.dart';
import 'unread_count_provider.dart';

class InboxState {
  const InboxState({required this.items, required this.nextCursor, this.loadingMore = false});

  final List<AppNotification> items;
  final String? nextCursor;
  final bool loadingMore;

  InboxState copyWith({List<AppNotification>? items, bool? loadingMore}) =>
      InboxState(items: items ?? this.items, nextCursor: nextCursor, loadingMore: loadingMore ?? this.loadingMore);
}

/// Hộp thư. Đánh dấu đã đọc cập nhật màn hình NGAY rồi mới gọi API; API lỗi thì trả lại đúng như cũ và
/// ném lỗi để màn hình báo — người dùng không được thấy "đã đọc" khi server chưa ghi nhận.
class NotificationInboxNotifier extends AsyncNotifier<InboxState> {
  NotificationsApi get _api => ref.read(notificationsApiProvider);

  @override
  Future<InboxState> build() async {
    final page = await ref.watch(notificationsApiProvider).list();
    return InboxState(items: page.items, nextCursor: page.nextCursor);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || current.nextCursor == null || current.loadingMore) return;
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final page = await _api.list(cursor: current.nextCursor);
      state = AsyncData(InboxState(items: [...current.items, ...page.items], nextCursor: page.nextCursor));
    } catch (_) {
      state = AsyncData(current);
      rethrow;
    }
  }

  Future<void> markRead(String id) async {
    final before = state.value;
    if (before == null) return;
    final now = DateTime.now();
    state = AsyncData(before.copyWith(items: [for (final n in before.items) n.id == id ? n.markedRead(now) : n]));
    try {
      await _api.markRead(id);
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
    ref.invalidate(unreadCountProvider);
  }

  Future<void> markAllRead() async {
    final before = state.value;
    if (before == null) return;
    final now = DateTime.now();
    state = AsyncData(before.copyWith(items: [for (final n in before.items) n.markedRead(now)]));
    try {
      await _api.markAllRead();
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
    ref.invalidate(unreadCountProvider);
  }
}

/// autoDispose: mở lại màn là tải lại từ đầu.
final notificationInboxProvider =
    AsyncNotifierProvider.autoDispose<NotificationInboxNotifier, InboxState>(NotificationInboxNotifier.new);
