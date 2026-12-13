import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../../core/widgets/snack_bar_now.dart';
import '../../groups/data/groups_service.dart';
import '../data/expense_categories_service.dart';
import '../data/expenses_service.dart';
import '../domain/expense_approval.dart';
import 'receipt_viewer.dart';

/// Chạm một khoản chi trong nhóm → xem đủ: ai trả, phần chia từng người, mô tả, hóa đơn.
/// Đọc từ bản lưu trên máy nên xem được cả khi mất mạng. [onEdit] null = không có nút Sửa
/// (không phải người tạo, khoản đã khóa, hoặc đang chờ gửi).
Future<void> showExpenseDetailSheet(
  BuildContext context, {
  required GroupDetail group,
  required CachedExpense expense,
  required String? myMemberId,
  VoidCallback? onEdit,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => ExpenseDetailSheet(group: group, expense: expense, myMemberId: myMemberId, onEdit: onEdit),
  );
}

class ExpenseDetailSheet extends ConsumerWidget {
  const ExpenseDetailSheet({
    required this.group,
    required this.expense,
    required this.myMemberId,
    this.onEdit,
    super.key,
  });

  final GroupDetail group;
  final CachedExpense expense;
  final String? myMemberId;
  final VoidCallback? onEdit;

  String _name(String memberId) {
    final matches = group.members.where((m) => m.id == memberId);
    final name = matches.isEmpty ? 'Một thành viên' : matches.first.displayName;
    return memberId == myMemberId ? '$name (Bạn)' : name;
  }

  static String _approvalHeading(String status) => switch (status) {
        'PENDING_APPROVAL' => 'Chờ đồng thuận',
        'REJECTED' => 'Bị từ chối — người tạo cần sửa hoặc xoá',
        _ => 'Đồng thuận',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final hidden = ref.watch(amountsHiddenProvider);
    final item = expense.summary;
    final description = expense.description;
    final receiptUrl = expense.receiptUrl;
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    // Danh mục đã bị xóa (chưa đồng bộ lại) thì không tìm thấy tên → không hiện.
    final categoryName = expense.categoryId == null
        ? null
        : (ref.watch(groupCategoriesProvider(group.id)).value ?? const <ExpenseCategory>[])
            .where((c) => c.id == expense.categoryId)
            .firstOrNull
            ?.name;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.title, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            formatVndForDisplay(item.amount),
            style: text.headlineSmall?.copyWith(fontWeight: FontWeight.bold, color: scheme.primary),
          ),
          const SizedBox(height: 4),
          Text('${_name(item.paidByMemberId)} trả · ${formatActivityTime(item.spentAt)}', style: muted),
          if (categoryName != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.sell_outlined, size: 16, color: scheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Expanded(child: Text(categoryName, style: muted)),
              ],
            ),
          ],
          if (item.status == 'LOCKED') ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.lock_outline_rounded, size: 16, color: scheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Expanded(child: Text('Đã khóa — không sửa được nữa', style: muted)),
              ],
            ),
          ],
          if (description != null && description.trim().isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(description),
          ],
          const SizedBox(height: 20),
          Text('Chia cho ${item.shares.length} người', style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          for (final share in item.shares)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _name(share.groupMemberId),
                      style: TextStyle(fontWeight: share.groupMemberId == myMemberId ? FontWeight.w700 : null),
                    ),
                  ),
                  Text(maskAmount(formatVndForDisplay(share.amount), hidden: hidden)),
                ],
              ),
            ),
          if (item.approvals.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(_approvalHeading(item.status), style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            for (final a in item.approvals)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(_name(a.memberId))),
                        _DecisionLabel(decision: a.decision),
                      ],
                    ),
                    if (a.decision == 'REJECTED' && a.reason != null) Text('“${a.reason}”', style: muted),
                  ],
                ),
              ),
          ],
          if (canDecide(item, myMemberId) && expense.syncState == SyncState.synced) ...[
            const SizedBox(height: 16),
            _ApprovalActions(groupId: group.id, expenseId: item.id),
          ],
          if (receiptUrl != null) ...[
            const SizedBox(height: 16),
            const Text('Hóa đơn', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () => showReceipt(context, NetworkImage(receiptUrl)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  receiptUrl,
                  height: 140,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  semanticLabel: 'Ảnh hóa đơn, chạm để phóng to',
                  errorBuilder: (context, error, stack) => Container(
                    height: 140,
                    color: scheme.surfaceContainerHighest,
                    alignment: Alignment.center,
                    child: const Text('Không tải được ảnh — chạm để thử lại'),
                  ),
                ),
              ),
            ),
          ],
          if (onEdit != null) ...[
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  onEdit!();
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Sửa khoản chi'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DecisionLabel extends StatelessWidget {
  const _DecisionLabel({required this.decision});

  final String decision;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, color) = switch (decision) {
      'APPROVED' => ('Đã đồng thuận', scheme.primary),
      'REJECTED' => ('Không đồng thuận', scheme.error),
      _ => ('Chưa trả lời', scheme.onSurfaceVariant),
    };
    return Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color));
  }
}

/// Nút Đồng thuận / Không đồng thuận — chỉ khi có mạng (ĐT-13). Xong thì kéo lại nhóm và đóng bảng.
class _ApprovalActions extends ConsumerStatefulWidget {
  const _ApprovalActions({required this.groupId, required this.expenseId});

  final String groupId;
  final String expenseId;

  @override
  ConsumerState<_ApprovalActions> createState() => _ApprovalActionsState();
}

class _ApprovalActionsState extends ConsumerState<_ApprovalActions> {
  bool _busy = false;

  Future<void> _decide({required bool approve}) async {
    String? reason;
    if (!approve) {
      reason = await showRejectReasonDialog(context);
      if (reason == null || !mounted) return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final service = ref.read(expensesServiceProvider);
      if (approve) {
        await service.approveExpense(widget.expenseId);
      } else {
        await service.rejectExpense(widget.expenseId, reason!);
      }
      await ref.read(groupSyncEngineProvider).refresh(widget.groupId, force: true);
      navigator.pop();
      messenger.showSnackBarNow(SnackBar(content: Text(approve ? 'Đã đồng thuận' : 'Đã gửi lý do không đồng thuận')));
    } catch (error) {
      messenger.showSnackBarNow(SnackBar(content: Text(userMessage(error))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(deviceOnlineProvider) && ref.watch(networkStatusProvider) != NetworkStatus.offline;
    final enabled = online && !_busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: enabled ? () => _decide(approve: false) : null,
                child: const Text('Không đồng thuận'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: enabled ? () => _decide(approve: true) : null,
                child: const Text('Đồng thuận'),
              ),
            ),
          ],
        ),
        if (!online)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Cần kết nối mạng để trả lời',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// Hộp thoại nhập lý do không đồng thuận; trả về lý do đã cắt khoảng trắng, hoặc null nếu huỷ.
Future<String?> showRejectReasonDialog(BuildContext context) =>
    showDialog<String>(context: context, builder: (_) => const _RejectReasonDialog());

class _RejectReasonDialog extends StatefulWidget {
  const _RejectReasonDialog();

  @override
  State<_RejectReasonDialog> createState() => _RejectReasonDialogState();
}

class _RejectReasonDialogState extends State<_RejectReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reason = _controller.text.trim();
    return AlertDialog(
      title: const Text('Không đồng thuận'),
      content: TextField(
        key: const Key('reject-reason-field'),
        controller: _controller,
        autofocus: true,
        maxLength: 500,
        maxLines: 3,
        decoration: const InputDecoration(labelText: 'Lý do', hintText: 'VD: Tôi không tham gia bữa này'),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Huỷ')),
        FilledButton(
          onPressed: reason.isEmpty ? null : () => Navigator.of(context).pop(reason),
          child: const Text('Gửi'),
        ),
      ],
    );
  }
}
