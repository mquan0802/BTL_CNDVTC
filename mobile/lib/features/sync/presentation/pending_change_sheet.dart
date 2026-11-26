import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/queue/outbox_store.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Sheet của một thao tác sửa/xóa khoản chi đã đồng bộ đang chờ gửi (spec G3-8, Mục 7.2).
Future<void> showPendingChangeSheet(BuildContext context, {required OutboxOp op}) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => _PendingChangeSheet(op: op),
    );

class _PendingChangeSheet extends ConsumerWidget {
  const _PendingChangeSheet({required this.op});

  final OutboxOp op;

  bool get _isDelete => op.op == OutboxOp.deleteExpense;

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final label = _isDelete ? 'Hủy xóa' : 'Hủy thay đổi';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('$label?'),
        content: Text(_isDelete
            ? 'Khoản chi sẽ không bị xóa nữa.'
            : 'Thay đổi chưa gửi sẽ bị bỏ, khoản chi giữ như trên máy chủ.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Quay lại')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(label)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(outboxStoreProvider).remove(op.localId);
      if (context.mounted) Navigator.of(context).pop();
    } on OutboxEditRejected catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sending = ref.read(outboxStoreProvider).isSending(op.localId);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${op.preview['title']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(_isDelete ? 'Đang chờ xóa trên máy chủ' : 'Thay đổi đang chờ gửi lên máy chủ'),
            const SizedBox(height: 16),
            if (!_isDelete) ...[
              FilledButton.tonal(
                onPressed: sending
                    ? null
                    : () {
                        Navigator.of(context).pop();
                        context.push('${AppRoute.createExpense}?groupId=${op.groupId}&expenseId=${op.targetId}');
                      },
                child: const Text('Sửa tiếp'),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton(
              onPressed: sending ? null : () => _cancel(context, ref),
              child: Text(_isDelete ? 'Hủy xóa' : 'Hủy thay đổi'),
            ),
          ],
        ),
      ),
    );
  }
}
