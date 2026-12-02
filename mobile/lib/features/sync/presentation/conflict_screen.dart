import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/queue/outbox_store.dart';
import '../../../core/offline/sync/conflict_rules.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../expenses/presentation/create_expense_screen.dart';
import '../domain/conflict_view.dart';

/// Màn xung đột kiểu git (spec G3-8, Mục 7.3): hai bản cạnh nhau, người dùng chọn hoặc gộp tay.
class ConflictScreen extends ConsumerStatefulWidget {
  const ConflictScreen({required this.localId, super.key});

  final String localId;

  @override
  ConsumerState<ConflictScreen> createState() => _ConflictScreenState();
}

class _ConflictScreenState extends ConsumerState<ConflictScreen> {
  /// Chặn bấm lần hai khi lần đầu còn chờ: hai lần `maybePop` sẽ đóng luôn màn bên dưới.
  bool _busy = false;

  Future<bool> _confirm(BuildContext context, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('$action?'),
          content: const Text('Thay đổi của bạn sẽ không được áp dụng. Việc này được ghi vào nhật ký nhóm.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Quay lại')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(action)),
          ],
        ),
      ) ??
      false;

  Future<void> _act(OutboxOp op, ConflictAction action) async {
    if (_busy) return;
    _busy = true;
    var closing = false;
    try {
      final outbox = ref.read(outboxStoreProvider);
      final server = op.conflict!.server;
      void openForm(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
      switch (action) {
        case ConflictAction.merge:
          openForm(CreateExpenseScreen(groupId: op.groupId, conflictLocalId: op.localId));
          return;
        case ConflictAction.compensate:
          openForm(CreateExpenseScreen(groupId: op.groupId, compensateLocalId: op.localId));
          return;
        case ConflictAction.resend:
          // build() không hiện "Gửi lại" khi thiếu bản máy chủ; vẫn chặn ở đây cho chắc.
          if (server == null) return;
          await outbox.rebase(op.localId, server: server, preview: rebasePreview(server, op.preview, op.body));
        case ConflictAction.keepServer:
          if (!await _confirm(context, action.label)) return;
          await outbox.markDiscard(op.localId, DiscardReason.userKeptServer);
        case ConflictAction.discard:
          if (!await _confirm(context, action.label)) return;
          await outbox.remove(op.localId);
      }
      unawaited(ref.read(outboxSenderProvider).flush());
      // Giữ `_busy`: màn đang đóng, không nhận thêm thao tác nào.
      closing = true;
      if (mounted) unawaited(Navigator.of(context).maybePop());
    } finally {
      if (!closing) _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final op = ref.watch(outboxOpProvider(widget.localId)).value;
    final conflict = op?.conflict;
    if (op == null || conflict == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Xung đột')),
        body: const EmptyStateView(message: 'Xung đột này đã được xử lý', icon: Icons.check_circle_outline_rounded),
      );
    }
    final server = conflict.server;
    final members = ref.watch(groupDetailProvider(op.groupId)).value?.members ?? const [];
    final names = {for (final m in members) m.id: m.displayName};
    final advice = conflictAdvice(
      conflict,
      isDelete: op.op == OutboxOp.deleteExpense,
      amountDiffers: server != null && server['amount'] != op.preview['amount'],
    );
    final scheme = Theme.of(context).colorScheme;
    const bold = TextStyle(fontWeight: FontWeight.w700);
    Widget cell(String text, {TextStyle? style}) =>
        Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(text, style: style));

    return Scaffold(
      appBar: AppBar(title: Text('Xung đột: ${op.preview['title']}')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(12)),
            child: Text(advice.message, style: TextStyle(color: scheme.onErrorContainer)),
          ),
          const SizedBox(height: 16),
          if (server == null)
            const Text('Không lấy được bản trên máy chủ.')
          else
            Table(
              columnWidths: const {0: FlexColumnWidth(1.2), 1: FlexColumnWidth(), 2: FlexColumnWidth()},
              children: [
                TableRow(children: [cell('Trường', style: bold), cell('Máy chủ', style: bold), cell('Của bạn', style: bold)]),
                for (final row in compareRows(server: server, op: op, memberNames: names))
                  TableRow(children: [
                    cell(row.editedByMe ? '${row.label} ✎' : row.label),
                    cell(row.server),
                    cell(row.mine, style: row.differs ? bold : null),
                  ]),
              ],
            ),
          const SizedBox(height: 24),
          // Không lấy được bản máy chủ thì không có gì để gửi lại lên trên.
          for (final action in advice.actions.where((a) => server != null || a != ConflictAction.resend)) ...[
            action == ConflictAction.merge
                ? FilledButton(onPressed: () => _act(op, action), child: Text(action.label))
                : OutlinedButton(onPressed: () => _act(op, action), child: Text(action.label)),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
