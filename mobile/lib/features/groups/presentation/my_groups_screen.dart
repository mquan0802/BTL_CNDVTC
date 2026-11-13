import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/expense_filter.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/amount_visibility_button.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/shimmer.dart';
import '../../friends/data/friends_service.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../../share_channels/presentation/share_link_bottom_sheet.dart';
import '../data/groups_service.dart';
import 'create_group_screen.dart';

/// Danh sách bạn bè xếp A→Z theo tên đã bỏ dấu (Đ đứng cạnh D, không bị dồn cuối).
final _friendsProvider = FutureProvider.autoDispose<List<Friend>>(
  (ref) async {
    ref.refetchOnReconnect();
    final friends = await ref.watch(friendsServiceProvider).getFriends();
    return [...friends]..sort((a, b) => foldVietnamese(a.displayName).compareTo(foldVietnamese(b.displayName)));
  },
);

/// Cùng bộ màu avatar chữ cái với màn chi tiết nhóm: (nền, chữ).
const _avatarPalette = [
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
    final groupCount = ref.watch(myGroupsProvider).value?.length;
    final friendCount = ref.watch(_friendsProvider).value?.length;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              // Máy hẹp hoặc chữ phóng to: tiêu đề tự cắt, nút con mắt vẫn nguyên.
                              Flexible(
                                child: Text(
                                  'Nhóm của tôi',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: colorScheme.onSurface),
                                ),
                              ),
                              AmountVisibilityButton(color: colorScheme.onSurfaceVariant),
                            ],
                          ),
                          Text(
                            'Bạn đang tham gia ${groupCount ?? '…'} nhóm chi tiêu',
                            style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: () => _createGroup(context, ref),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text('Tạo nhóm', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(25),
                  ),
                  child: TabBar(
                    indicator: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(25),
                      boxShadow: [
                        BoxShadow(color: colorScheme.shadow.withValues(alpha: 0.08), blurRadius: 4, offset: const Offset(0, 1)),
                      ],
                    ),
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicatorPadding: const EdgeInsets.all(3),
                    dividerColor: Colors.transparent,
                    labelColor: colorScheme.onSurface,
                    unselectedLabelColor: colorScheme.onSurfaceVariant,
                    labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    tabs: [
                      _CountTab(label: 'Nhóm của tôi', count: groupCount),
                      _CountTab(label: 'Bạn bè', count: friendCount),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Expanded(child: TabBarView(children: [_GroupsTab(), _FriendsTab()])),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountTab extends StatelessWidget {
  const _CountTab({required this.label, required this.count});

  final String label;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Tab chia đều bề rộng: máy hẹp hoặc chữ phóng to thì nhãn tự cắt, số đếm vẫn nguyên.
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (count != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('$count', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            ),
          ],
        ],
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
            itemBuilder: (context, i) => _GroupCard(group: groups[i], palette: _avatarPalette[i % _avatarPalette.length]),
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

// ─── Tab Bạn bè ────────────────────────────────────────────────────────────

class _FriendsTab extends ConsumerWidget {
  const _FriendsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncValueView<List<Friend>>(
      value: ref.watch(_friendsProvider),
      onRetry: () => ref.invalidate(_friendsProvider),
      loading: (_) => ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: const [SkeletonListTile(), SkeletonListTile(), SkeletonListTile()],
      ),
      data: (friends) {
        if (friends.isEmpty) return const _NoFriends();
        return RefreshIndicator(
          onRefresh: () => ref.refresh(_friendsProvider.future),
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
            itemCount: friends.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) => _FriendCard(
              friend: friends[i],
              palette: _avatarPalette[i % _avatarPalette.length],
            ),
          ),
        );
      },
    );
  }
}

class _FriendCard extends StatelessWidget {
  const _FriendCard({required this.friend, required this.palette});

  final Friend friend;
  final (Color, Color) palette;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final since = friend.friendDate;
    final initialBox = Container(
      width: 48,
      height: 48,
      color: palette.$1,
      alignment: Alignment.center,
      child: Text(
        friend.displayName.isEmpty ? '?' : friend.displayName[0].toUpperCase(),
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: palette.$2),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: friend.avatarUrl == null
                ? initialBox
                : Image.network(
                    friend.avatarUrl!,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => initialBox,
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  friend.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: colorScheme.onSurface),
                ),
                if (since != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.handshake_outlined, size: 14, color: colorScheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text(
                        'Bạn bè từ ${formatDateForDisplay(since)}',
                        style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Chưa có bạn: thay chữ "Chưa có dữ liệu" chung chung bằng lời mời gửi link kết bạn.
class _NoFriends extends ConsumerWidget {
  const _NoFriends();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final myId = ref.watch(userProfileNotifierProvider).value?.id;

    return Center(
      // Cuộn được: xoay ngang thì bề cao không đủ chứa cả khối.
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: colorScheme.primaryContainer, shape: BoxShape.circle),
              child: Icon(Icons.people_alt_outlined, size: 34, color: colorScheme.onPrimaryContainer),
            ),
            const SizedBox(height: 16),
            Text(
              'Chưa có bạn bè nào',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: colorScheme.onSurface),
            ),
            const SizedBox(height: 6),
            Text(
              'Gửi liên kết kết bạn qua Zalo, Messenger hoặc tin nhắn để mọi người thêm bạn.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: myId == null ? null : () => showShareLinkBottomSheet(context, link: friendShareLink(myId)),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
              label: const Text('Mời bạn bè', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}
