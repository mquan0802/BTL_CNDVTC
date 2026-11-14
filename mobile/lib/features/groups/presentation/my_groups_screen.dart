import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../core/widgets/tab_header.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../data/groups_service.dart';
import 'create_group_screen.dart';

/// Cùng bộ màu avatar chữ cái với màn chi tiết nhóm: (nền, chữ). Màn Bạn bè dùng chung.
const avatarPalette = [
  (Color(0xFFE8F5E9), Color(0xFF2E7D32)),
  (Color(0xFFFFF3E0), Color(0xFFEF6C00)),
  (Color(0xFFE3F2FD), Color(0xFF1565C0)),
  (Color(0xFFE0F2F1), Color(0xFF00897B)),
  (Color(0xFFF3E5F5), Color(0xFF8E24AA)),
];

const _green = Color(0xFF2E7D32);
const _red = Color(0xFFEF4444);

class MyGroupsScreen extends ConsumerWidget {
  const MyGroupsScreen({super.key});

  Future<void> _createGroup(BuildContext context, WidgetRef ref) async {
    final result = await showCreateGroupSheet(context);
    if (result == null) return;
    ref.read(groupSyncEngineProvider).syncMyGroups();
    if (context.mounted) context.push('${AppRoute.groups}/${result.id}');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    ref.watch(myGroupsOpenRefreshProvider);

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      floatingActionButton: FloatingActionButton(
        heroTag: 'my-groups-fab',
        shape: const CircleBorder(),
        onPressed: () => _createGroup(context, ref),
        child: const Icon(Icons.add_rounded, size: 30),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TabHeader.text('Nhóm'),
            const Expanded(child: _GroupsTab()),
          ],
        ),
      ),
    );
  }
}

// ─── Tab Nhóm ──────────────────────────────────────────────────────────────

class _GroupsTab extends ConsumerWidget {
  const _GroupsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deviceOffline = !ref.watch(deviceOnlineProvider);
    return AsyncValueView<List<GroupSummary>?>(
      value: ref.watch(myGroupsProvider),
      loading: (_) => ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: const [SkeletonListTile(), SkeletonListTile(), SkeletonListTile()],
      ),
      data: (groups) {
        if (groups == null) {
          return deviceOffline
              ? const EmptyStateView(
                  message: 'Chưa có dữ liệu ngoại tuyến. Cần kết nối mạng một lần để tải.',
                  icon: Icons.cloud_off_rounded,
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: const [SkeletonListTile(), SkeletonListTile(), SkeletonListTile()],
                );
        }
        if (groups.isEmpty) {
          return const EmptyStateView(message: 'Bạn chưa tham gia nhóm nào', icon: Icons.group_outlined);
        }
        return RefreshIndicator(
          onRefresh: () => ref.read(groupSyncEngineProvider).syncMyGroups(force: true),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
            itemCount: groups.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, i) => _GroupCard(group: groups[i], palette: avatarPalette[i % avatarPalette.length]),
          ),
        );
      },
    );
  }
}

class _GroupCard extends ConsumerWidget {
  const _GroupCard({required this.group, required this.palette});

  final GroupSummary group;
  final (Color, Color) palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final finance = ref.watch(groupFinanceProvider(group.id)).value;
    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    // Nhóm chưa đồng bộ lần nào trên máy: chưa có số tự tính nên hiện skeleton.
    final stats = finance == null || !finance.synced
        ? null
        : (
            expenseCount: finance.expenseCount,
            totalSpent: finance.totalSpent,
            myBalance: finance.balanceOfUser(myUserId),
          );
    final initial = group.name.isEmpty ? '?' : group.name[0].toUpperCase();
    final role = group.myRole == 'OWNER' ? 'Chủ nhóm' : 'Thành viên';
    void open() => context.push('${AppRoute.groups}/${group.id}');

    return Material(
      color: colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: open,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(color: palette.$1, borderRadius: BorderRadius.circular(14)),
                      alignment: Alignment.center,
                      child: Text(initial, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: palette.$2)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            group.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: colorScheme.onSurface),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            stats == null ? role : '$role · ${stats.expenseCount} khoản chi',
                            style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    stats == null
                        ? (finance == null
                            ? const Shimmer(child: SkeletonBox(width: 70, height: 16))
                            : Text('—', style: TextStyle(color: colorScheme.onSurfaceVariant)))
                        : _BalanceLabel(balance: stats.myBalance),
                  ],
                ),
              ),
              Divider(height: 1, color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    Icon(Icons.receipt_long_outlined, size: 15, color: colorScheme.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Expanded(
                      child: stats == null
                          ? (finance == null
                              ? const Shimmer(child: SkeletonBox(width: 90, height: 12))
                              : Text('Chưa đồng bộ', style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant)))
                          : Text(
                              'Tổng chi: ${formatVndCompact(stats.totalSpent)}',
                              style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                            ),
                    ),
                    Text('Xem chi tiết', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colorScheme.onSurface)),
                    Icon(Icons.chevron_right_rounded, size: 18, color: colorScheme.onSurfaceVariant),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BalanceLabel extends ConsumerWidget {
  const _BalanceLabel({required this.balance});

  final String balance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = BigInt.parse(balance);
    final hidden = ref.watch(amountsHiddenProvider);
    final (color, label, sign) = value > BigInt.zero
        ? (_green, 'Bạn cần nhận', '+')
        : value < BigInt.zero
            ? (_red, 'Bạn nợ', '')
            : (Theme.of(context).colorScheme.onSurfaceVariant, 'Đã cân bằng', '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(maskAmount('$sign${formatVndCompact(balance)}', hidden: hidden), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color)),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    );
  }
}
