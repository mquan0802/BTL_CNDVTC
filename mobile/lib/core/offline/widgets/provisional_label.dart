import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../cache/network_status.dart';

class ProvisionalLabel extends ConsumerWidget {
  const ProvisionalLabel({required this.groupId, this.color, super.key});

  final String groupId;
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(isProvisionalProvider(groupId))) return const SizedBox.shrink();
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.cloud_off_rounded, size: 12, color: c),
        const SizedBox(width: 4),
        Text('Số liệu tạm tính, chưa đồng bộ', style: TextStyle(fontSize: 11, color: c)),
      ],
    );
  }
}
