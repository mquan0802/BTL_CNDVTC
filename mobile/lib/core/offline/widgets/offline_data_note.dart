import 'package:flutter/material.dart';

import '../../format/formatters.dart';

/// Dòng báo cho màn chỉ-đọc được khi offline: đang xem bản lưu từ lúc nào, và thao tác nào phải chờ mạng.
class OfflineDataNote extends StatelessWidget {
  const OfflineDataNote({required this.savedAt, required this.actionsNeedingNetwork, super.key});

  /// Null = dữ liệu vẫn là lần tải gần nhất trong phiên này, chỉ là vừa mất mạng.
  final DateTime? savedAt;

  /// Ví dụ "Thu hồi, gỡ tài khoản".
  final String actionsNeedingNetwork;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final when = savedAt == null ? '' : ' — hiện dữ liệu lúc ${formatDateTimeForDisplay(savedAt!)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.cloud_off_rounded, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Đang ngoại tuyến$when. $actionsNeedingNetwork cần có mạng.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
