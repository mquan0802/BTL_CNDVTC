import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/money/money.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../bank_listener/data/bank_listener_bridge.dart';
import '../../bank_listener/presentation/listener_hints.dart';
import '../../groups/data/groups_service.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../domain/my_member.dart';
import 'settlement_plan_screen.dart';

class BalancesTab extends ConsumerStatefulWidget {
  const BalancesTab({required this.group, super.key});

  final GroupDetail group;

  @override
  ConsumerState<BalancesTab> createState() => _BalancesTabState();
}

class _BalancesTabState extends ConsumerState<BalancesTab> {
  Timer? _pullTimer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _startPullTimer();
    // ponytail: bản sao của _startPullTimer ở group_detail_screen.dart; gộp thành một mixin khi G1-10 xong.
    _lifecycle = AppLifecycleListener(onResume: _startPullTimer, onPause: _stopPullTimer);
  }

  @override
  void dispose() {
    _stopPullTimer();
    _lifecycle.dispose();
    super.dispose();
  }

  void _startPullTimer() {
    _pullTimer?.cancel();
    _pullTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (ref.read(networkStatusProvider) == NetworkStatus.offline) return;
      ref.read(groupSyncEngineProvider).refresh(widget.group.id);
    });
  }

  void _stopPullTimer() {
    _pullTimer?.cancel();
    _pullTimer = null;
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final finance = ref.watch(groupFinanceProvider(group.id));
    final myMemberId = myMemberIdOf(group, ref.watch(userProfileNotifierProvider).value?.id);
    final names = {for (final m in group.members) m.id: m.displayName};
    // Màu avatar theo vị trí trong danh sách thành viên — ổn định dù thứ tự số dư đổi.
    final colorIndex = {for (var i = 0; i < group.members.length; i++) group.members[i].id: i};
    final hidden = ref.watch(amountsHiddenProvider);

    return finance.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Không đọc được số dư: ${userMessage(e)}')),
      data: (summary) {
        final rows = summary.balances.entries.toList()
          ..sort((a, b) => parseMoney(b.value, allowNegative: true).compareTo(parseMoney(a.value, allowNegative: true)));
        final balanced = summary.balances.values.every((v) => v == '0');
        final owed = myMemberId != null &&
            parseMoney(summary.balances[myMemberId] ?? '0', allowNegative: true) > BigInt.zero;
        final nudge = creditorHint(ref.watch(listenerStatusProvider).value ?? ListenerStatus.unsupported, owed: owed);

        return Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                children: [
                  if (nudge != null)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.notifications_active_outlined),
                        title: Text(nudge),
                        trailing: TextButton(
                          onPressed: () => context.push(AppRoute.bankListener),
                          child: const Text('Bật'),
                        ),
                      ),
                    ),
                  if (balanced)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: Text('Nhóm đã cân bằng')),
                    )
                  else ...[
                    for (final row in rows)
                      _BalanceRow(
                        name: names[row.key] ?? row.key,
                        isMe: row.key == myMemberId,
                        colorIndex: colorIndex[row.key] ?? 0,
                        balance: parseMoney(row.value, allowNegative: true),
                        hidden: hidden,
                      ),
                  ],
                  const SizedBox(height: 16),
                  if (myMemberId != null)
                    FilledButton(
                      onPressed: () => _openPlan(context),
                      child: const Text('Kế hoạch thanh toán'),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  void _openPlan(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SettlementPlanScreen(group: widget.group),
    ));
  }
}

/// Một thẻ số dư: nhãn chữ "được nhận / cần trả / đã cân bằng" kèm số có dấu. Thẻ của mình tô nhạt màu chủ đạo.
class _BalanceRow extends StatelessWidget {
  const _BalanceRow({
    required this.name,
    required this.isMe,
    required this.colorIndex,
    required this.balance,
    required this.hidden,
  });

  final String name;
  final bool isMe;
  final int colorIndex;
  final BigInt balance;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brand = BrandColors.of(context);
    final (label, color) = balance > BigInt.zero
        ? ('được nhận', scheme.primary)
        : balance < BigInt.zero
            ? ('cần trả', scheme.error)
            : ('đã cân bằng', scheme.onSurfaceVariant);
    final (avatarBg, avatarFg) = isMe ? (brand.fill, brand.onFill) : avatarColors(colorIndex);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: isMe
          ? BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.primary.withValues(alpha: 0.3)),
            )
          : cardDecoration(scheme),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: avatarBg,
            foregroundColor: avatarFg,
            child: Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        isMe ? '$name (Bạn)' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: brand.fill, borderRadius: BorderRadius.circular(6)),
                        child: Text(
                          'BẠN',
                          style: TextStyle(color: brand.onFill, fontSize: 9, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
          if (balance != BigInt.zero) ...[
            const SizedBox(width: 8),
            Text(
              maskAmount(formatVndSigned(balance.toString()), hidden: hidden),
              style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ],
        ],
      ),
    );
  }
}
