import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import 'unread_count_provider.dart';

/// Chuông trên Home: huy hiệu số chưa đọc, bấm mở hộp thư.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final count = ref.watch(unreadCountProvider).value ?? 0;

    return Semantics(
      button: true,
      label: count > 0 ? 'Thông báo, $count chưa đọc' : 'Thông báo',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () async {
          await context.push(AppRoute.notifications);
          if (!context.mounted) return;
          ref.invalidate(unreadCountProvider); // đọc xong quay lại thì huy hiệu phải đúng
        },
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: colorScheme.shadow.withValues(alpha: 0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Badge(
            isLabelVisible: count > 0,
            label: Text(count > 99 ? '99+' : '$count'),
            child: Icon(Icons.notifications_none_rounded, color: colorScheme.onSurfaceVariant, size: 22),
          ),
        ),
      ),
    );
  }
}
