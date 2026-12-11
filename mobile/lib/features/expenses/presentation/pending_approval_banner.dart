import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/cache/offline_providers.dart';
import '../../search/data/expense_search_service.dart';
import '../domain/expense_approval.dart';

/// "N khoản chi chờ bạn đồng thuận" ở đầu màn nhóm — đọc từ bản lưu trên máy, chỉ báo, không lọc.
class PendingApprovalBanner extends ConsumerStatefulWidget {
  const PendingApprovalBanner({required this.groupId, required this.myMemberId, super.key});

  final String groupId;
  final String? myMemberId;

  @override
  ConsumerState<PendingApprovalBanner> createState() => _PendingApprovalBannerState();
}

class _PendingApprovalBannerState extends ConsumerState<PendingApprovalBanner> {
  late final _expenses =
      ref.read(groupFinanceRepositoryProvider).watchExpenses(widget.groupId, const ExpenseSearchFilter());

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _expenses,
      builder: (context, snapshot) {
        final count =
            (snapshot.data?.items ?? const []).where((e) => awaitsMyDecision(e.summary, widget.myMemberId)).length;
        if (count == 0) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        return Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: [
              Icon(Icons.how_to_vote_outlined, color: scheme.onTertiaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$count khoản chi chờ bạn đồng thuận — chạm khoản có nhãn "Chờ bạn đồng thuận" để trả lời',
                  style: TextStyle(color: scheme.onTertiaryContainer),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
