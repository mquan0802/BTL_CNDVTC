import 'package:flutter/material.dart';

import '../../../core/offline/queue/outbox_store.dart';

/// Dải dưới thanh ngoại tuyến (spec G3-8, Mục 7.1). Nơi gọi chỉ dựng khi `snapshot.total > 0`.
class SyncStatusBanner extends StatelessWidget {
  const SyncStatusBanner({required this.snapshot, required this.onTap, this.safeTop = false, super.key});

  final OutboxSnapshot snapshot;
  final VoidCallback onTap;

  /// Dải nằm trên cùng màn (không có thanh Ngoại tuyến phía trên) → chừa chỗ thanh trạng thái hệ thống.
  final bool safeTop;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final urgent = snapshot.needsAction.isNotEmpty;
    final text =
        urgent ? '${snapshot.needsAction.length} thay đổi cần xử lý' : '${snapshot.total} thay đổi chờ đồng bộ';
    final color = urgent ? scheme.onErrorContainer : scheme.onSecondaryContainer;
    return Material(
      color: urgent ? scheme.errorContainer : scheme.secondaryContainer,
      child: SafeArea(
        top: safeTop,
        bottom: false,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Icon(urgent ? Icons.sync_problem_rounded : Icons.sync_rounded, size: 16, color: color),
                const SizedBox(width: 8),
                Expanded(child: Text(text, style: TextStyle(fontSize: 12, color: color))),
                Icon(Icons.chevron_right_rounded, size: 16, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
