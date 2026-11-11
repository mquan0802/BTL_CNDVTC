import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../../../core/offline/queue/outbox_store.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../groups/presentation/queued_expense_sheet.dart';
import 'conflict_screen.dart';
import 'pending_change_sheet.dart';

/// Mọi thao tác chờ, đang gửi và cần xử lý của người đang đăng nhập (spec G3-8, Mục 7.2).
class SyncStatusScreen extends ConsumerWidget {
  const SyncStatusScreen({super.key});

  static String _kind(OutboxOp op) => switch (op.op) {
        OutboxOp.updateExpense => 'Sửa',
        OutboxOp.deleteExpense => 'Xóa',
        _ => 'Tạo',
      };

  void _open(BuildContext context, OutboxOp op, OutboxSnapshot snapshot) {
    if (op.conflict != null) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ConflictScreen(localId: op.localId)));
    } else if (op.op == OutboxOp.createExpense) {
      final state = snapshot.dead.contains(op)
          ? SyncState.dead
          : (snapshot.sendingIds.contains(op.localId) ? SyncState.sending : SyncState.pending);
      showQueuedExpenseSheet(context,
          groupId: op.groupId, expense: CachedExpense.fromJson(op.preview, syncState: state, op: op));
    } else {
      showPendingChangeSheet(context, op: op);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(outboxSnapshotProvider).value;
    final groupNames = {for (final g in ref.watch(myGroupsProvider).value ?? const []) g.id: g.name};
    final online = ref.watch(connectivityStateProvider) == ConnectivityState.online;
    final scheme = Theme.of(context).colorScheme;

    List<Widget> section(String title, List<OutboxOp> ops, OutboxSnapshot snapshot) => [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text('$title (${ops.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          for (final op in ops)
            Builder(builder: (context) {
              final urgent = op.conflict != null || snapshot.dead.contains(op);
              return ListTile(
                leading: Icon(urgent ? Icons.warning_amber_rounded : Icons.schedule_rounded,
                    color: urgent ? scheme.error : null),
                title: Text('${op.preview['title']}'),
                subtitle: Text('${groupNames[op.groupId] ?? 'Nhóm'} · ${_kind(op)} · '
                    '${formatDateTimeForDisplay(op.createdAt.toLocal())}'),
                onTap: () => _open(context, op, snapshot),
              );
            }),
        ];

    return Scaffold(
      appBar: AppBar(title: const Text('Trạng thái đồng bộ')),
      body: snapshot == null
          ? const Center(child: CircularProgressIndicator())
          : snapshot.total == 0
              ? const EmptyStateView(message: 'Mọi thay đổi đã được đồng bộ', icon: Icons.cloud_done_rounded)
              : ListView(
                  children: [
                    if (snapshot.needsAction.isNotEmpty) ...section('Cần xử lý', snapshot.needsAction, snapshot),
                    if (snapshot.sending.isNotEmpty) ...section('Đang gửi', snapshot.sending, snapshot),
                    if (snapshot.waiting.isNotEmpty) ...section('Đang chờ', snapshot.waiting, snapshot),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: FilledButton.tonal(
                        onPressed: online ? () => unawaited(ref.read(outboxSenderProvider).flush()) : null,
                        child: const Text('Thử lại ngay'),
                      ),
                    ),
                  ],
                ),
    );
  }
}
