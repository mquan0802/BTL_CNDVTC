import 'package:flutter/material.dart';

import '../data/expenses_service.dart';
import '../domain/expense_approval.dart';

/// Nhãn đồng thuận của một khoản chi trong danh sách; khoản đã đủ đồng thuận không có nhãn.
class ApprovalChip extends StatelessWidget {
  const ApprovalChip({required this.expense, required this.myMemberId, super.key});

  final ExpenseSummary expense;
  final String? myMemberId;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (String, Color)? look = switch (expense.status) {
      'REJECTED' => ('Bị từ chối', scheme.error),
      'PENDING_APPROVAL' when awaitsMyDecision(expense, myMemberId) => ('Chờ bạn đồng thuận', scheme.tertiary),
      'PENDING_APPROVAL' => ('Chờ đồng thuận', scheme.onSurfaceVariant),
      _ => null,
    };
    if (look == null) return const SizedBox.shrink();
    final (label, color) = look;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.how_to_vote_outlined, size: 12, color: color),
        const SizedBox(width: 3),
        Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }
}
