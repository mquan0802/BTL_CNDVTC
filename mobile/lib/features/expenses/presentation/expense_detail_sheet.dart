import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../groups/data/groups_service.dart';
import '../data/expense_categories_service.dart';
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
