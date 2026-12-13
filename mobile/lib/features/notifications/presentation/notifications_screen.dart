import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/card_back_button.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../domain/notification_models.dart';
import 'notification_inbox_notifier.dart';
import 'unread_count_provider.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Hộp thư thông báo. Chỉ đánh dấu đã đọc khi người dùng CHỦ ĐỘNG bấm (một dòng, hoặc "Đọc tất cả") —
/// mở màn này không tính (spec Mục 12, như GitHub/Plane/Gmail).
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  /// Bộ lọc "Chưa đọc" — lọc trên phần đã tải về máy.
  bool _unreadOnly = false;

  @override
  Widget build(BuildContext context) {
    final inbox = ref.watch(notificationInboxProvider);
    final notifier = ref.read(notificationInboxProvider.notifier);
    final localUnread = inbox.value?.items.where((n) => !n.isRead).length ?? 0;
    // Số chưa đọc của máy chủ (tính cả trang chưa tải); chưa có thì đếm trên máy.
    final unread = ref.watch(unreadCountProvider).value ?? localUnread;
    final colorScheme = Theme.of(context).colorScheme;
    final page = pageColor(colorScheme);

    return Scaffold(
      backgroundColor: page,
      appBar: AppBar(
        backgroundColor: page,
        centerTitle: false,
        titleSpacing: Navigator.of(context).canPop() ? 4 : 20,
        leading: Navigator.of(context).canPop() ? const CardBackButton() : null,
        leadingWidth: 56,
        title: const Text('Thông báo', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: TextButton(
              style: TextButton.styleFrom(
                backgroundColor: localUnread > 0 ? tintColor(colorScheme) : null,
                foregroundColor: colorScheme.primary,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                minimumSize: const Size(0, 34),
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              onPressed: localUnread > 0 ? () => _run(context, notifier.markAllRead) : null,
              child: const Text('Đọc tất cả'),
            ),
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
          final items = _unreadOnly ? state.items.where((n) => !n.isRead).toList() : state.items;
          final showLoadMore = state.nextCursor != null;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Row(
                  children: [
                    _FilterChip(label: 'Tất cả', selected: !_unreadOnly, onTap: () => setState(() => _unreadOnly = false)),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Chưa đọc',
                      count: unread,
                      selected: _unreadOnly,
                      onTap: () => setState(() => _unreadOnly = true),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => ref.refresh(notificationInboxProvider.future),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    children: [
                      if (items.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: Center(child: Text('Không có thông báo chưa đọc')),
                        ),
                      for (var i = 0; i < items.length; i++) ...[
                        if (i == 0 || _dayKey(items[i].createdAt) != _dayKey(items[i - 1].createdAt))
                          _SectionHeader(label: _dayLabel(items[i].createdAt)),
                        _NotificationTile(
                          notification: items[i],
                          onTap: () => _open(context, ref, items[i]),
                        ),
                      ],
                      if (showLoadMore)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Center(
                            child: state.loadingMore
                                ? const CircularProgressIndicator()
                                : OutlinedButton(
                                    onPressed: () => _run(context, notifier.loadMore),
                                    child: const Text('Tải thêm'),
                                  ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static DateTime _dayKey(DateTime t) {
    final local = t.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  /// Tiêu đề nhóm theo ngày: Hôm nay / Hôm qua / N ngày trước (trong tuần) / ngày cụ thể.
  static String _dayLabel(DateTime t) {
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day).difference(_dayKey(t)).inDays;
    final label = switch (days) {
      0 => 'Hôm nay',
      1 => 'Hôm qua',
      > 1 && < 7 => '$days ngày trước',
      _ => formatDateForDisplay(t.toLocal()),
    };
    return label.toUpperCase();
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

/// Chip lọc dạng viên: chọn thì tô đậm màu chủ đạo; [count] > 0 thì kèm huy hiệu số.
class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap, this.count = 0});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final brand = BrandColors.of(context);
    final fg = selected ? brand.onFill : colorScheme.onSurface;
    return Material(
      color: selected ? brand.fill : cardColor(colorScheme),
      shape: StadiumBorder(side: selected ? BorderSide.none : BorderSide(color: colorScheme.outlineVariant)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
              if (count > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected ? brand.onFill.withValues(alpha: 0.2) : tintColor(colorScheme),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      color: selected ? brand.onFill : colorScheme.primary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 14, 0, 10),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
}

/// Số tiền ("10.001đ", "2.000 đ") và tên trong ngoặc kép ("truip") trong nội dung thông báo — in đậm.
final _emphasis = RegExp(r'"[^"]+"|\d[\d.]*\s?đ');

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final brand = BrandColors.of(context);
    final unread = !notification.isRead;
    final (icon, iconBg, iconFg) = _styleFor(notification.type, colorScheme);
    final body = notification.body;

    return Padding(
      key: ValueKey('notification-${notification.id}'),
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: unread
            ? BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colorScheme.primary.withValues(alpha: 0.3)),
              )
            : cardDecoration(colorScheme),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
                    child: Icon(icon, color: iconFg, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          notification.title,
                          style: TextStyle(fontSize: 14, fontWeight: unread ? FontWeight.w700 : FontWeight.w600),
                        ),
                        if (body.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text.rich(
                            TextSpan(children: [
                              for (final part in _splitEmphasis(body))
                                TextSpan(
                                  text: part.$1,
                                  style: part.$2
                                      ? TextStyle(fontWeight: FontWeight.w700, color: colorScheme.onSurface)
                                      : null,
                                ),
                            ]),
                            style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          formatActivityTime(notification.createdAt),
                          style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  if (unread)
                    Container(
                      key: ValueKey('unread-dot-${notification.id}'),
                      margin: const EdgeInsets.only(left: 8, top: 4),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: brand.fill, shape: BoxShape.circle),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Tách [text] thành các đoạn (chữ, có in đậm không) theo [_emphasis].
  static List<(String, bool)> _splitEmphasis(String text) {
    final parts = <(String, bool)>[];
    var start = 0;
    for (final m in _emphasis.allMatches(text)) {
      if (m.start > start) parts.add((text.substring(start, m.start), false));
      parts.add((m[0]!, true));
      start = m.end;
    }
    if (start < text.length) parts.add((text.substring(start), false));
    return parts;
  }

  /// Icon + nền/chữ pastel theo loại: vàng = khoản chi, xanh dương = người/nhóm, xanh lá = thanh toán,
  /// đỏ = nhắc nợ / bị từ chối, tím = định kỳ.
  static (IconData, Color, Color) _styleFor(String type, ColorScheme scheme) => switch (type) {
        'DEBT_REMINDER' => (Icons.alarm_rounded, const Color(0xFFFEE2E2), const Color(0xFFDC2626)),
        'CREDIT_SHARE_REQUESTED' => (Icons.share_rounded, const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
        'PAYOUT_ACCOUNT_CHANGED' => (Icons.gpp_maybe_rounded, const Color(0xFFFEE2E2), const Color(0xFFDC2626)),
        'SETTLEMENT_REJECTED' => (Icons.payments_rounded, const Color(0xFFFEE2E2), const Color(0xFFDC2626)),
        'FRIEND_REQUEST' || 'GROUP_JOIN_REQUEST' || 'GROUP_MEMBER_ADDED' =>
          (Icons.person_add_alt_1_rounded, const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
        'SYSTEM_ANNOUNCEMENT' => (Icons.campaign_rounded, tintColor(scheme), scheme.primary),
        _ when type.startsWith('SETTLEMENT_') =>
          (Icons.payments_rounded, const Color(0xFFDCFCE7), const Color(0xFF15803D)),
        _ when type.startsWith('RECURRING_') =>
          (Icons.event_repeat_rounded, const Color(0xFFEDE9FE), const Color(0xFF6D28D9)),
        _ => (Icons.receipt_long_rounded, const Color(0xFFFEF3C7), const Color(0xFFB45309)),
      };
}
