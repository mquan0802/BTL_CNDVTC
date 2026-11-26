import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../../../core/offline/queue/outbox_store.dart';
import '../../../core/offline/sync/dead_letter_advice.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Sheet của một khoản chi chưa lên máy chủ: đang chờ (Sửa / Xóa) hoặc bị từ chối (đề xuất xử lý).
Future<void> showQueuedExpenseSheet(BuildContext context, {required String groupId, required CachedExpense expense}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => _QueuedExpenseSheet(groupId: groupId, expense: expense),
    );

class _QueuedExpenseSheet extends ConsumerWidget {
  const _QueuedExpenseSheet({required this.groupId, required this.expense});

  final String groupId;
  final CachedExpense expense;

  String get _localId => expense.summary.id;

  Future<bool> _confirm(BuildContext context, {required String title, required String message, required String action}) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Hủy')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(action)),
          ],
        ),
      ) ??
      false;

  Future<void> _remove(BuildContext context, WidgetRef ref, {required String title, required String action}) async {
    final ok = await _confirm(
      context,
      title: title,
      message: 'Khoản chi này chưa từng được lưu lên máy chủ. Bỏ đi sẽ mất vĩnh viễn.',
      action: action,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(outboxStoreProvider).remove(_localId);
      if (context.mounted) Navigator.of(context).pop();
    } on OutboxEditRejected catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(e.message)));
    }
  }

  void _openEditor(BuildContext context, String param) {
    Navigator.of(context).pop();
    context.push('${AppRoute.createExpense}?groupId=$groupId&$param=$_localId');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sending = expense.syncState == SyncState.sending;
    if (expense.syncState != SyncState.dead) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(expense.summary.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(sending ? 'Khoản chi đang được gửi lên máy chủ' : 'Khoản chi đang chờ gửi lên máy chủ'),
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: sending ? null : () => _openEditor(context, 'pendingLocalId'),
                child: const Text('Sửa'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: sending ? null : () => _remove(context, ref, title: 'Xóa khoản chi chưa đồng bộ?', action: 'Xóa'),
                child: const Text('Xóa'),
              ),
            ],
          ),
        ),
      );
    }

    return FutureBuilder<OutboxOp?>(
      future: ref.read(outboxStoreProvider).find(_localId),
      builder: (context, snapshot) {
        final op = snapshot.data;
        if (op == null) return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
        final advice = adviceFor(status: op.errorStatus, code: op.errorCode, serverMessage: op.errorMessage);
        final scheme = Theme.of(context).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(expense.summary.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Chưa lưu được lên máy chủ', style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Text(advice.message),
                if (advice.hint != null) ...[
                  const SizedBox(height: 4),
                  Text(advice.hint!, style: TextStyle(color: scheme.onSurfaceVariant)),
                ],
                const SizedBox(height: 16),
                for (final action in advice.actions) ...[
                  switch (action) {
                    DeadLetterAction.resend => FilledButton(
                        onPressed: () async {
                          await ref.read(outboxStoreProvider).revive(_localId);
                          unawaited(ref.read(outboxSenderProvider).flush());
                          if (context.mounted) Navigator.of(context).pop();
                        },
                        child: Text(action.label),
                      ),
                    DeadLetterAction.editAndResend => FilledButton.tonal(
                        onPressed: () => _openEditor(context, 'deadLocalId'),
                        child: Text(action.label),
                      ),
                    DeadLetterAction.discard => OutlinedButton(
                        onPressed: () => _remove(context, ref, title: 'Bỏ khoản chi này?', action: 'Bỏ'),
                        child: Text(action.label),
                      ),
                  },
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
