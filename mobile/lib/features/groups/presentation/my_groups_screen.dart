import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/expense_filter.dart';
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
import 'group_labels_sheet.dart';

/// Màu avatar chữ cái (nền, chữ) lấy từ bảng màu theme — đổi theo màu chủ đạo admin chọn. Xoay vòng 3 tông
/// primary/secondary/tertiary để các ô cạnh nhau vẫn phân biệt được. Màn Bạn bè dùng chung.
(Color, Color) avatarPalette(ColorScheme scheme, int index) => switch (index % 3) {
      0 => (scheme.primaryContainer, scheme.onPrimaryContainer),
      1 => (scheme.secondaryContainer, scheme.onSecondaryContainer),
      _ => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
    };

const _red = Color(0xFFEF4444);

Future<void> _createGroup(BuildContext context, WidgetRef ref) async {
  final result = await showCreateGroupSheet(context);
  if (result == null) return;
  ref.read(groupSyncEngineProvider).syncMyGroups();
  if (context.mounted) context.push('${AppRoute.groups}/${result.id}');
}

class MyGroupsScreen extends ConsumerWidget {
  const MyGroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    ref.watch(myGroupsOpenRefreshProvider);
    final activeCount = ref.watch(myGroupsProvider).value?.where((g) => !g.isArchived).length ?? 0;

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
            TabHeader(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Flexible(child: Text('Nhóm')),
                      if (activeCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$activeCount hoạt động',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    'Chia tiền thông minh & rõ ràng',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const Expanded(child: _GroupsTab()),
          ],
        ),
      ),
    );
  }
}

// ─── Tab Nhóm ──────────────────────────────────────────────────────────────

/// Tìm theo tên nhóm (bỏ dấu) và một bộ lọc duy nhất: tab ngang "Đang hoạt động" / "Đã chốt sổ" (ARCHIVED).
class _GroupsTab extends ConsumerStatefulWidget {
  const _GroupsTab();

  @override
  ConsumerState<_GroupsTab> createState() => _GroupsTabState();
}

class _GroupsTabState extends ConsumerState<_GroupsTab> {
  String _query = '';
  bool _archivedTab = false;

  /// Id nhãn đang lọc; null = tất cả.
  String? _labelId;

  @override
  Widget build(BuildContext context) {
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
          return EmptyStateView(
            message: 'Bạn chưa tham gia nhóm nào',
            icon: Icons.group_outlined,
            actionLabel: 'Tạo nhóm đầu tiên',
            onAction: () => _createGroup(context, ref),
          );
        }
        final colorScheme = Theme.of(context).colorScheme;
        final active = groups.where((g) => !g.isArchived).toList();
        final archived = groups.where((g) => g.isArchived).toList();
        final q = foldVietnamese(_query.trim());
        // Nhãn lấy từ chính danh sách nhóm đã lưu → hàng lọc chạy cả khi ngoại tuyến.
        final labels = {for (final g in groups) for (final l in g.labels) l.id: l}.values.toList()
          ..sort((a, b) => a.title.compareTo(b.title));
        final labelId = labels.any((l) => l.id == _labelId) ? _labelId : null; // nhãn vừa bị xóa → bỏ lọc
        final visible = [
          for (final g in _archivedTab ? archived : active)
            if ((q.isEmpty || foldVietnamese(g.name).contains(q)) &&
                (labelId == null || g.labels.any((l) => l.id == labelId)))
              g,
        ];

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: InputDecoration(
                        hintText: 'Tìm tên nhóm',
                        prefixIcon: const Icon(Icons.search_rounded),
                        isDense: true,
                        filled: true,
                        fillColor: colorScheme.surface,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _LabelFilterButton(
                    labels: labels,
                    selected: labels.where((l) => l.id == labelId).firstOrNull,
                    onSelected: (id) => setState(() => _labelId = id),
                  ),
                ],
              ),
            ),
            DefaultTabController(
              length: 2,
              initialIndex: _archivedTab ? 1 : 0,
              child: TabBar(
                onTap: (i) => setState(() => _archivedTab = i == 1),
                tabs: [
                  Tab(text: 'Đang hoạt động (${active.length})'),
                  Tab(text: 'Đã chốt sổ (${archived.length})'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => ref.read(groupSyncEngineProvider).syncMyGroups(force: true),
                child: visible.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 48),
                            child: Text(
                              q.isNotEmpty || labelId != null
                                  ? 'Không có nhóm nào khớp'
                                  : _archivedTab
                                      ? 'Chưa có nhóm nào đã chốt sổ'
                                      : 'Không có nhóm nào đang hoạt động',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colorScheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
                        itemCount: visible.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, i) => _GroupCard(
                          group: visible[i],
                          palette: avatarPalette(colorScheme, groups.indexOf(visible[i])),
                        ),
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Nút lọc theo nhãn dạng dropdown cạnh ô tìm kiếm; mục cuối mở bảng quản lý nhãn (tạo nhãn không cần mở nhóm).
class _LabelFilterButton extends StatelessWidget {
  const _LabelFilterButton({required this.labels, required this.selected, required this.onSelected});

  final List<GroupLabel> labels;
  final GroupLabel? selected;
  final ValueChanged<String?> onSelected;

  static const _all = '';
  static const _manage = '#manage';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = selected != null;
    Widget dot(String? color) =>
        CircleAvatar(radius: 5, backgroundColor: parseLabelColor(color) ?? scheme.outline);
    Widget check(bool on) => SizedBox(width: 24, child: on ? const Icon(Icons.check_rounded, size: 18) : null);

    return PopupMenuButton<String>(
      key: const Key('label-filter'),
      tooltip: 'Lọc theo nhãn',
      position: PopupMenuPosition.under,
      onSelected: (v) => switch (v) {
        _manage => showManageLabelsSheet(context),
        _all => onSelected(null),
        _ => onSelected(v),
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: _all, child: Row(children: [check(!active), const Text('Tất cả nhãn')])),
        for (final l in labels)
          PopupMenuItem(
            value: l.id,
            child: Row(children: [
              check(selected?.id == l.id),
              dot(l.color),
              const SizedBox(width: 8),
              Flexible(child: Text(l.title, overflow: TextOverflow.ellipsis)),
            ]),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: _manage,
          child: Row(children: [
            SizedBox(width: 24, child: Icon(Icons.edit_outlined, size: 18)),
            Text('Quản lý nhãn…'),
          ]),
        ),
      ],
      child: Container(
        height: 48,
        constraints: const BoxConstraints(maxWidth: 130),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: active ? scheme.primaryContainer : scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? scheme.primary : scheme.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            active ? dot(selected!.color) : const Icon(Icons.label_outline_rounded, size: 18),
            const SizedBox(width: 6),
            Flexible(child: Text(selected?.title ?? 'Nhãn', overflow: TextOverflow.ellipsis)),
            const Icon(Icons.arrow_drop_down_rounded),
          ],
        ),
      ),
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
        onLongPress: () => showGroupLabelsSheet(context, group.id),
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
                      child:
                          Text(initial, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: palette.$2)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Flexible(
                                child: Text(
                                  group.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              _StatusChip(archived: group.isArchived),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            stats == null ? role : '$role · ${stats.expenseCount} khoản chi',
                            style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                          ),
                          if (group.labels.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                for (final l in group.labels.take(3))
                                  GroupLabelChip(text: l.title, color: parseLabelColor(l.color)),
                                if (group.labels.length > 3) GroupLabelChip(text: '+${group.labels.length - 3}'),
                              ],
                            ),
                          ],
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
                              : Text('Chưa đồng bộ',
                                  style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant)))
                          : Text(
                              'Tổng chi: ${formatVndCompact(stats.totalSpent)}',
                              style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                            ),
                    ),
                    Text('Xem chi tiết',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colorScheme.onSurface)),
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
        ? (Theme.of(context).colorScheme.primary, 'Bạn cần nhận', '+')
        : value < BigInt.zero
            ? (_red, 'Bạn nợ', '')
            : (Theme.of(context).colorScheme.onSurfaceVariant, 'Đã cân bằng', '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(maskAmount('$sign${formatVndForDisplay(balance)}', hidden: hidden),
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color)),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.archived});

  final bool archived;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: archived ? scheme.surfaceContainerHighest : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        archived ? 'Đã chốt sổ' : 'Đang hoạt động',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: archived ? scheme.onSurfaceVariant : scheme.onPrimaryContainer,
        ),
      ),
    );
  }
}
