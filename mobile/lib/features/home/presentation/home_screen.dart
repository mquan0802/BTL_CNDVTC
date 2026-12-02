import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/router/app_router.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/saved_image.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../../core/widgets/amount_visibility_button.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../core/widgets/tab_header.dart';
import '../../groups/data/groups_service.dart';
import '../../groups/presentation/create_group_screen.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../domain/balance_summary.dart';

/// Màn hình Home chính — hiển thị tổng quan chi tiêu nhóm.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context),
              const SizedBox(height: 16),
              _buildBalanceCard(context),
              const SizedBox(height: 24),
              _buildQuickActions(context),
              const SizedBox(height: 24),
              _buildRecentGroups(context),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Header ──────────────────────────────────────────────────────────────

  Widget _buildHeader(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final profile = ref.watch(userProfileNotifierProvider).value;
    final name = profile?.name ?? '';
    final avatarUrl = profile?.avatarUrl;
    final hasAvatar = avatarUrl != null && avatarUrl.isNotEmpty;
    final savedAvatar = ref.watch(savedAvatarProvider).value;
    return TabHeader(
      leading: CircleAvatar(
        radius: 22,
        backgroundColor: colorScheme.primaryContainer,
        backgroundImage: hasAvatar ? savedOrNetworkImage(savedAvatar, avatarUrl) : null,
        child: hasAvatar
            ? null
            : Text(
                name.isEmpty ? '?' : name[0].toUpperCase(),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
      ),
      title: profile == null
          ? const Align(
              alignment: Alignment.centerLeft,
              child: Shimmer(child: SkeletonBox(width: 140, height: 18)),
            )
          : Text(name),
    );
  }

  // ─── Balance Card ────────────────────────────────────────────────────────

  /// Số dư của tôi trong nhóm, tự tính từ kho — cùng nguồn với tab Nhóm, nên đổi ngay khi thêm chi /
  /// thanh toán. `myBalance` máy chủ gửi kèm danh sách chỉ mới lại khi đồng bộ danh sách nhóm,
  /// nên chỉ dùng khi nhóm chưa từng đồng bộ trên máy.
  String? _myBalanceOf(GroupSummary group) {
    final finance = ref.watch(groupFinanceProvider(group.id)).value;
    if (finance == null || !finance.synced) return group.myBalance;
    return finance.balanceOfUser(ref.watch(userProfileNotifierProvider).value?.id);
  }

  Widget _buildBalanceCard(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hidden = ref.watch(amountsHiddenProvider);
    final groups = ref.watch(myGroupsProvider).value;
    final summary = groups == null ? null : summarizeBalances(groups, balanceOf: _myBalanceOf);
    // null = danh sách nhóm chưa tải xong (khung shimmer); '—' = có nhóm chưa có số dư, không đoán số.
    String? show(BigInt Function(BalanceSummary s) pick) =>
        groups == null ? null : summary == null ? '—' : formatVndSigned(pick(summary).toString());
    final green = colorScheme.primary;
    const red = Color(0xFFEF4444);
    final net = summary?.net;
    final netColor = net == null || net == BigInt.zero
        ? colorScheme.onSurfaceVariant
        : net.isNegative
            ? red
            : green;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: colorScheme.shadow.withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title row
            // Tiêu đề co lại khi chật để nhãn đồng bộ ("N chờ đồng bộ") luôn hiện đủ trên màn hẹp.
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Tổng số dư của bạn',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      AmountVisibilityButton(color: colorScheme.onSurfaceVariant, size: 18),
                    ],
                  ),
                ),
                const _SyncBadge(),
              ],
            ),
            const SizedBox(height: 12),
            // Total balance
            _amount(
              show((s) => s.net),
              hidden: hidden,
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: netColor),
              skeletonWidth: 160,
              skeletonHeight: 32,
            ),
            if (net == BigInt.zero)
              Text('Đã cân bằng', style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            // Breakdown
            Divider(color: colorScheme.outlineVariant, height: 1),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildBalanceDetail(
                    context,
                    icon: Icons.arrow_downward_rounded,
                    iconColor: green,
                    iconBgColor: colorScheme.primaryContainer,
                    label: 'Cần nhận',
                    amount: show((s) => s.receivable),
                    // Bằng 0 thì màu trung tính — xanh/đỏ chỉ dành cho số thật sự cần chú ý.
                    amountColor: summary?.receivable == BigInt.zero ? colorScheme.onSurfaceVariant : green,
                    hidden: hidden,
                  ),
                ),
                Container(
                  width: 1,
                  height: 50,
                  color: colorScheme.outlineVariant,
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => context.push(AppRoute.payables),
                    child: _buildBalanceDetail(
                      context,
                      icon: Icons.arrow_upward_rounded,
                      iconColor: red,
                      iconBgColor: const Color(0xFFFEE2E2),
                      label: 'Bạn nợ',
                      amount: show((s) => -s.payable),
                      amountColor: summary?.payable == BigInt.zero ? colorScheme.onSurfaceVariant : red,
                      hidden: hidden,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Số tiền đã che theo nút ẩn số; [text] null (đang tải) thì hiện khung shimmer cùng cỡ.
  Widget _amount(
    String? text, {
    required bool hidden,
    required TextStyle style,
    double skeletonWidth = 80,
    double skeletonHeight = 15,
  }) =>
      text == null
          ? Shimmer(child: SkeletonBox(width: skeletonWidth, height: skeletonHeight))
          : Text(maskAmount(text, hidden: hidden), style: style);

  Widget _buildBalanceDetail(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String label,
    required String? amount,
    required Color amountColor,
    required bool hidden,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconBgColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                _amount(
                  amount,
                  hidden: hidden,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: amountColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Quick Actions ───────────────────────────────────────────────────────

  Widget _buildQuickActions(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Thao tác nhanh',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _buildActionButton(
                context,
                icon: Icons.receipt_long_rounded,
                label: 'Thêm chi tiêu',
                gradient: [colorScheme.primaryContainer, colorScheme.primaryContainer],
                textColor: colorScheme.onPrimaryContainer,
                iconColor: colorScheme.onPrimaryContainer,
                isHighlighted: true,
                onTap: () => context.push(AppRoute.createExpense),
              ),
              const SizedBox(width: 12),
              _buildActionButton(
                context,
                icon: Icons.group_add_rounded,
                label: 'Tạo nhóm',
                gradient: [
                  colorScheme.surfaceContainerHighest,
                  colorScheme.surfaceContainerHighest,
                ],
                textColor: colorScheme.onSurface,
                iconColor: colorScheme.onSurface,
                isHighlighted: false,
                onTap: () async {
                  final result = await showCreateGroupSheet(context);
                  if (result == null) return;
                  ref.read(groupSyncEngineProvider).syncMyGroups();
                  if (!context.mounted) return;
                  context.push('${AppRoute.groups}/${result.id}');
                },
              ),
              const SizedBox(width: 12),
              _buildActionButton(
                context,
                icon: Icons.payments_rounded,
                label: 'Thanh toán',
                gradient: [
                  colorScheme.surfaceContainerHighest,
                  colorScheme.surfaceContainerHighest,
                ],
                textColor: colorScheme.onSurface,
                iconColor: colorScheme.onSurface,
                isHighlighted: false,
                onTap: () => context.push(AppRoute.payables),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required List<Color> gradient,
    required Color textColor,
    required bool isHighlighted,
    Color? iconColor,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: isHighlighted
                ? [
                    BoxShadow(
                      color: colorScheme.primary.withValues(alpha: 0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: colorScheme.shadow.withValues(alpha: 0.04),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Column(
            children: [
              Icon(icon, color: iconColor ?? colorScheme.onPrimary, size: 26),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Recent Groups ───────────────────────────────────────────────────────

  Widget _buildGroupsSkeleton(BuildContext context) => Column(
        children: [
          for (var i = 0; i < 3; i++) ...[
            _buildGroupCardSkeleton(context),
            const SizedBox(height: 12),
          ],
        ],
      );

  Widget _buildRecentGroups(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    ref.watch(myGroupsOpenRefreshProvider);
    final groupsAsync = ref.watch(myGroupsProvider);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          // Section header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Nhóm của bạn',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              GestureDetector(
                onTap: () => context.go(AppRoute.groups),
                child: Text(
                  'Xem tất cả',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          groupsAsync.when(
            loading: () => _buildGroupsSkeleton(context),
            error: (err, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                children: [
                  Expanded(child: Text(AppFailure.fromDio(err).message ?? 'Không tải được danh sách nhóm')),
                  TextButton(
                    onPressed: () => ref.read(groupSyncEngineProvider).syncMyGroups(force: true),
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            ),
            // null = máy chưa từng tải danh sách nhóm: vẫn là skeleton, không phải "chưa có nhóm".
            data: (groups) => groups == null
                ? _buildGroupsSkeleton(context)
                : groups.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('Bạn chưa tham gia nhóm nào'),
                  )
                : Column(
                    children: [
                      for (final group in groups) ...[
                        _buildGroupCard(context, group: group),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// Khung thẻ nhóm khi chưa có dữ liệu — khớp layout `_buildGroupCard` để
  /// không bị "nhảy" bố cục lúc data về.
  Widget _buildGroupCardSkeleton(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Shimmer(
        child: Row(
          children: [
            SkeletonBox(width: 48, height: 48, borderRadius: 14),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 120, height: 14),
                  SizedBox(height: 8),
                  SkeletonBox(width: 70, height: 10),
                ],
              ),
            ),
            SkeletonBox(width: 20, height: 20, borderRadius: 10),
          ],
        ),
      ),
    );
  }

  /// Số dư của mình trong nhóm: xanh = mình cần nhận, đỏ = mình đang nợ, xám = cân bằng.
  Widget _buildGroupBalance(BuildContext context, String myBalance) {
    final colorScheme = Theme.of(context).colorScheme;
    final amount = BigInt.parse(myBalance);
    final isZero = amount == BigInt.zero;
    final color = isZero
        ? colorScheme.onSurfaceVariant
        : amount.isNegative
            ? colorScheme.error
            : colorScheme.primary;
    final label = isZero
        ? 'Đã cân bằng'
        : amount.isNegative
            ? 'Bạn nợ'
            : 'Bạn cần nhận';
    final display = maskAmount(formatVndSigned(myBalance), hidden: ref.watch(amountsHiddenProvider));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(display, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color)),
        Text(label, style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant)),
      ],
    );
  }

  Widget _buildGroupCard(BuildContext context, {required GroupSummary group}) {
    final colorScheme = Theme.of(context).colorScheme;
    final initial = group.name.isEmpty ? '?' : group.name[0].toUpperCase();

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.push('${AppRoute.groups}/${group.id}'),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: colorScheme.shadow.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // Group icon
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Text(
                  initial,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: colorScheme.onPrimaryContainer),
                ),
              ),
            ),
            const SizedBox(width: 14),
            // Group info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    group.myRole == 'OWNER' ? 'Chủ nhóm' : 'Thành viên',
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            if (_myBalanceOf(group) case final balance?) _buildGroupBalance(context, balance),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

/// Nhãn đồng bộ trên thẻ số dư (spec 2026-11-14 Mục 5.3): ngoại tuyến → cần xử lý → chờ gửi → đã đồng bộ.
/// Bấm mở màn Trạng thái đồng bộ.
class _SyncBadge extends ConsumerWidget {
  const _SyncBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;
    final snapshot = ref.watch(outboxSnapshotProvider).value;
    final urgent = snapshot?.needsAction.length ?? 0;
    final waiting = snapshot?.total ?? 0;
    final (icon, label, fg, bg) = offline
        ? (Icons.cloud_off_rounded, 'Ngoại tuyến', scheme.onSurfaceVariant, scheme.surfaceContainerHighest)
        : urgent > 0
            ? (Icons.sync_problem_rounded, '$urgent cần xử lý', const Color(0xFFB91C1C), const Color(0xFFFEE2E2))
            : waiting > 0
                ? (Icons.sync_rounded, '$waiting chờ đồng bộ', const Color(0xFFB45309), const Color(0xFFFEF3C7))
                : (Icons.check_circle, 'Đã đồng bộ', scheme.primary, scheme.primaryContainer);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.push(AppRoute.syncStatus),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: fg, size: 14),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
