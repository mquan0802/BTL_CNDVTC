import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/formatters.dart';
import '../../../core/money/money.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../groups/data/groups_service.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../domain/my_member.dart';
import 'pending_banner.dart';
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
    final colorScheme = Theme.of(context).colorScheme;
    final finance = ref.watch(groupFinanceProvider(group.id));
    final myMemberId = myMemberIdOf(group, ref.watch(userProfileNotifierProvider).value?.id);
    final names = {for (final m in group.members) m.id: m.displayName};

    return finance.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Không đọc được số dư: $e')),
      data: (summary) {
        final rows = summary.balances.entries.toList()
          ..sort((a, b) => parseMoney(b.value, allowNegative: true).compareTo(parseMoney(a.value, allowNegative: true)));
        final balanced = summary.balances.values.every((v) => v == '0');

        return Column(
          children: [
            PendingConfirmationBanner(group: group, onTap: () => _openPlan(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (balanced)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: Text('Nhóm đã cân bằng')),
                    )
                  else ...[
                    const Text('Số dương nghĩa là nhóm đang nợ bạn', style: TextStyle(fontSize: 12)),
                    const SizedBox(height: 8),
                    for (final row in rows)
                      ListTile(
                        title: Text(names[row.key] ?? row.key),
                        trailing: Text(
                          formatVndCompact(row.value),
                          style: TextStyle(
                            color: row.value == '0'
                                ? colorScheme.onSurfaceVariant
                                : row.value.startsWith('-')
                                    ? colorScheme.error
                                    : colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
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
