import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/cache/sync_models.dart';
import '../../groups/data/groups_service.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../domain/my_member.dart';
import 'settlement_providers.dart';

/// Số thanh toán đang chờ mình xác nhận. Hàm thuần để kiểm riêng.
int countAwaitingForMe(Iterable<CachedSettlement> items, {required String? myMemberId}) {
  if (myMemberId == null) return 0;
  return items.where((s) => s.status == 'AWAITING_CONFIRMATION' && s.payeeMemberId == myMemberId).length;
}

/// Banner đầu chi tiết nhóm và trong tab Số dư (quyết định 2 của spec G1-12).
class PendingConfirmationBanner extends ConsumerWidget {
  const PendingConfirmationBanner({required this.group, required this.onTap, super.key});

  final GroupDetail group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    final myMemberId = myMemberIdOf(group, myUserId);
    final items = ref.watch(openSettlementsProvider(group.id)).value ?? const <CachedSettlement>[];
    final count = countAwaitingForMe(items, myMemberId: myMemberId);
    if (count == 0) return const SizedBox.shrink();

    return Material(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text('Có $count thanh toán chờ bạn xác nhận'),
        ),
      ),
    );
  }
}
