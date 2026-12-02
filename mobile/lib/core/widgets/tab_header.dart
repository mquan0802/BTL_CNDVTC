import 'package:flutter/material.dart';

import '../../features/notifications/presentation/notification_bell.dart';
import '../theme/app_theme.dart';

/// Header chung cho 4 tab chính: [leading] tuỳ chọn, tiêu đề lớn, [actions] dạng icon, chuông thông báo cuối.
/// Tiêu đề tự cắt khi chật (máy hẹp, chữ phóng to) để các nút bên phải luôn đủ chỗ.
class TabHeader extends StatelessWidget {
  const TabHeader({required this.title, this.leading, this.actions = const [], super.key});

  /// Thường là [Text] — dùng [TabHeader.text]; Trang chủ truyền khung shimmer khi hồ sơ chưa tải.
  final Widget title;
  final Widget? leading;
  final List<Widget> actions;

  TabHeader.text(String text, {Widget? leading, List<Widget> actions = const [], Key? key})
      : this(title: Text(text), leading: leading, actions: actions, key: key);

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: DefaultTextStyle(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: colorScheme.onSurface),
              child: title,
            ),
          ),
          for (final action in actions) ...[action, const SizedBox(width: 8)],
          // Chuông trong ô tròn nền trắng, nổi lên nền trang như các thẻ.
          DecoratedBox(decoration: cardDecoration(colorScheme, radius: 20), child: const NotificationBell()),
        ],
      ),
    );
  }
}

/// Nút icon cùng cỡ với chuông thông báo (không nền) — để hàng nút bên phải header đồng đều.
class TabHeaderAction extends StatelessWidget {
  const TabHeaderAction({required this.icon, required this.tooltip, required this.onPressed, super.key});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        fixedSize: const Size(40, 40),
        foregroundColor: colorScheme.onSurfaceVariant,
      ),
      icon: Icon(icon, size: 22),
    );
  }
}
