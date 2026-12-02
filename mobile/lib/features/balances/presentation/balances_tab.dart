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
                padding: const EdgeInsets.all(16),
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

/// Một dòng số dư: nói bằng chữ "được nhận / cần trả / đã cân bằng" thay cho dấu +/- phải tự suy.
class _BalanceRow extends StatelessWidget {
  const _BalanceRow({required this.name, required this.isMe, required this.balance, required this.hidden});

  final String name;
  final bool isMe;
  final BigInt balance;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, color) = balance > BigInt.zero
        ? ('được nhận', scheme.primary)
        : balance < BigInt.zero
            ? ('cần trả', scheme.error)
            : ('đã cân bằng', scheme.onSurfaceVariant);

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
        child: Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      title: Text(
        isMe ? '$name (Bạn)' : name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontWeight: isMe ? FontWeight.w700 : FontWeight.w500),
      ),
      subtitle: Text(label, style: TextStyle(color: color)),
      trailing: balance == BigInt.zero
          ? null
          : Text(
              maskAmount(formatVndForDisplay(balance.abs().toString()), hidden: hidden),
              style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 16),
            ),
    );
  }
}
