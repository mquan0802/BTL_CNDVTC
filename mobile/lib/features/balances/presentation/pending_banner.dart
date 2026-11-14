import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../groups/data/groups_service.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../domain/my_member.dart';
import 'settlement_detail_screen.dart';
import 'settlement_providers.dart';

/// Số thanh toán đang chờ mình xác nhận. Hàm thuần để kiểm riêng.
int countAwaitingForMe(Iterable<CachedSettlement> items, {required String? myMemberId}) =>
    awaitingForMe(items, myMemberId: myMemberId).length;

/// Các thanh toán người khác đã báo chuyển cho mình, đang chờ mình xác nhận.
List<CachedSettlement> awaitingForMe(Iterable<CachedSettlement> items, {required String? myMemberId}) {
  if (myMemberId == null) return const [];
  return items.where((s) => s.status == 'AWAITING_CONFIRMATION' && s.payeeMemberId == myMemberId).toList();
}

/// Banner đầu chi tiết nhóm và trong tab Số dư (quyết định 2 của spec G1-12).
class PendingConfirmationBanner extends ConsumerWidget {
  const PendingConfirmationBanner({required this.group, required this.onTap, super.key});

  final GroupDetail group;
  final VoidCallback onTap;

  String _name(String memberId) {
    for (final m in group.members) {
      if (m.id == memberId) return m.displayName;
    }
    return 'Một thành viên';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    final myMemberId = myMemberIdOf(group, myUserId);
    final items = ref.watch(openSettlementsProvider(group.id)).value ?? const <CachedSettlement>[];
    final awaiting = awaitingForMe(items, myMemberId: myMemberId);
    if (awaiting.isEmpty) return const SizedBox.shrink();

    final hidden = ref.watch(amountsHiddenProvider);
    String money(String amount) => maskAmount(formatVndForDisplay(amount), hidden: hidden);
    final scheme = Theme.of(context).colorScheme;
    final single = awaiting.length == 1 ? awaiting.first : null;

    final String title;
    final String subtitle;
    if (single != null) {
      title = '${_name(single.payerMemberId)} báo đã chuyển ${money(single.amount)} cho bạn';
      subtitle = 'Kiểm tra tài khoản, nhận được rồi thì xác nhận';
    } else {
      final total = awaiting.fold(BigInt.zero, (sum, s) => sum + BigInt.parse(s.amount)).toString();
      final payers = {for (final s in awaiting) _name(s.payerMemberId)}.join(', ');
      title = '${awaiting.length} khoản tiền chờ bạn xác nhận';
      subtitle = 'Tổng ${money(total)} · từ $payers';
    }
    // Một khoản: mở thẳng chi tiết khoản đó (có nút "Xác nhận đã nhận"); nhiều khoản: về danh sách.
    final VoidCallback open = single == null
        ? onTap
        : () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => SettlementDetailScreen(group: group, settlementId: single.id),
            ));

    // Cùng kiểu với các banner chờ xử lý khác ở đầu màn nhóm (định kỳ, xin vào nhóm).
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: scheme.primary,
                  child: Icon(Icons.payments_rounded, color: scheme.onPrimary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onPrimaryContainer),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: scheme.onPrimaryContainer.withValues(alpha: 0.8)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (single != null)
                  FilledButton(
                    // Theme đặt nút Filled cao 48 và rộng hết — trong hàng phải thu lại.
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                    onPressed: open,
                    child: const Text('Xác nhận'),
                  )
                else
                  Icon(Icons.chevron_right_rounded, color: scheme.onPrimaryContainer),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
