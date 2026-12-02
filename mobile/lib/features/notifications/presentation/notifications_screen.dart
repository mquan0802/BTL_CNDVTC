import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../domain/notification_models.dart';
import 'notification_inbox_notifier.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Hộp thư thông báo. Chỉ đánh dấu đã đọc khi người dùng CHỦ ĐỘNG bấm (một dòng, hoặc "Đọc tất cả") —
/// mở màn này không tính (spec Mục 12, như GitHub/Plane/Gmail).
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(notificationInboxProvider);
    final notifier = ref.read(notificationInboxProvider.notifier);
    final hasUnread = inbox.value?.items.any((n) => !n.isRead) ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo'),
        actions: [
          TextButton(
            onPressed: hasUnread ? () => _run(context, notifier.markAllRead) : null,
            child: const Text('Đọc tất cả'),
          ),
        ],
      ),
      body: AsyncValueView<InboxState>(
        value: inbox,
        onRetry: () => ref.invalidate(notificationInboxProvider),
        data: (state) {
          if (state.items.isEmpty) {
            return const EmptyStateView(message: 'Chưa có thông báo nào', icon: Icons.notifications_none_rounded);
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(notificationInboxProvider.future),
            child: ListView.builder(
              itemCount: state.items.length + (state.nextCursor == null ? 0 : 1),
              itemBuilder: (context, index) {
                if (index == state.items.length) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: state.loadingMore
                          ? const CircularProgressIndicator()
                          : OutlinedButton(
                              onPressed: () => _run(context, notifier.loadMore),
                              child: const Text('Tải thêm'),
                            ),
                    ),
                  );
                }
                final notification = state.items[index];
                return _NotificationTile(
                  notification: notification,
                  onTap: () => _open(context, ref, notification),
                );
              },
            ),
          );
        },
      ),
    );
  }

  /// Mở màn đích trước, không phụ thuộc việc đánh dấu đã đọc: mất mạng vẫn xem được nhóm từ dữ liệu
  /// trên máy. Đánh dấu lỗi thì chỉ báo SnackBar (chấm chưa đọc hiện lại).
  Future<void> _open(BuildContext context, WidgetRef ref, AppNotification notification) async {
    final route = routeForNotification(notification.data);
    if (route != null) context.push(route).ignore();
    if (!notification.isRead) {
      await _run(context, () => ref.read(notificationInboxProvider.notifier).markRead(notification.id));
    }
  }

  /// Chạy một thao tác; lỗi thì báo bằng SnackBar thay vì để văng. `true` nếu thành công.
  static Future<bool> _run(BuildContext context, Future<void> Function() action) async {
    try {
      await action();
      return true;
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(userMessage(error))));
      }
      return false;
    }
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      key: ValueKey('notification-${notification.id}'),
      leading: Icon(_iconFor(notification.type), color: colorScheme.primary),
      title: Text(
        notification.title,
        style: TextStyle(fontWeight: notification.isRead ? FontWeight.normal : FontWeight.bold),
      ),
      subtitle: Text('${notification.body}\n${formatActivityTime(notification.createdAt)}'),
      isThreeLine: true,
      trailing: notification.isRead
          ? null
          : Container(
              key: ValueKey('unread-dot-${notification.id}'),
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: colorScheme.primary, shape: BoxShape.circle),
            ),
      onTap: onTap,
    );
  }

  static IconData _iconFor(String type) => switch (type) {
        'DEBT_REMINDER' => Icons.alarm_rounded,
        'FRIEND_REQUEST' || 'GROUP_JOIN_REQUEST' => Icons.person_add_alt_1_rounded,
        'GROUP_MEMBER_ADDED' => Icons.group_add_rounded,
        'SYSTEM_ANNOUNCEMENT' => Icons.campaign_rounded,
        _ when type.startsWith('SETTLEMENT_') => Icons.payments_rounded,
        _ when type.startsWith('RECURRING_') => Icons.event_repeat_rounded,
        _ => Icons.receipt_long_rounded,
      };
}
