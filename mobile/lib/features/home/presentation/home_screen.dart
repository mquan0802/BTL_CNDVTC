import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/router/app_router.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../../core/widgets/amount_visibility_button.dart';
import '../../../core/widgets/shimmer.dart';
import '../../groups/data/groups_service.dart';
import '../../groups/presentation/create_group_screen.dart';
import '../../notifications/presentation/notification_bell.dart';

/// Màn hình Home chính — hiển thị tổng quan chi tiêu nhóm.
///
/// Dữ liệu fix cứng tạm thời, sẽ thay bằng API khi có.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context),
              _buildTabBar(context),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          // Avatar
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colorScheme.primaryContainer,
              border: Border.all(color: colorScheme.primary, width: 2),
            ),
            child: const Center(
              child: Text('🐻', style: TextStyle(fontSize: 22)),
            ),
          ),
          const SizedBox(width: 12),
          // Name
          Expanded(
            child: Text(
              'Nguyễn T.Hoài',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
          ),
          // Chuông thông báo — huy hiệu số chưa đọc, bấm mở hộp thư
          const NotificationBell(),
        ],
      ),
    );
  }

  // ─── Tab Bar ─────────────────────────────────────────────────────────────

  Widget _buildTabBar(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Container(
        height: 42,
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(25),
        ),
        child: TabBar(
          controller: _tabController,
          indicator: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(25),
            boxShadow: [
              BoxShadow(
                color: colorScheme.shadow.withValues(alpha: 0.08),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: Colors.transparent,
          labelColor: colorScheme.onSurface,
          unselectedLabelColor: colorScheme.onSurfaceVariant,
          labelStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
          tabs: const [
            Tab(text: 'Trang chủ'),
            Tab(text: 'Nhóm của tôi'),
          ],
        ),
      ),
    );
  }

  // ─── Balance Card ────────────────────────────────────────────────────────

  Widget _buildBalanceCard(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hidden = ref.watch(amountsHiddenProvider);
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      'Tổng số dư của bạn',
                      style: TextStyle(
                        fontSize: 14,
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    AmountVisibilityButton(color: colorScheme.onSurfaceVariant, size: 18),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle,
                        color: Color(0xFF4CAF50),
                        size: 14,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Đã đồng bộ',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF2E7D32),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Total balance
            Text(
              maskAmount('+800,000đ', hidden: hidden),
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Color(0xFF2E7D32),
              ),
            ),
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
                    iconColor: const Color(0xFF2E7D32),
                    iconBgColor: const Color(0xFFE8F5E9),
                    label: 'Cần nhận',
                    amount: maskAmount('+1,250,000đ', hidden: hidden),
                    amountColor: const Color(0xFF2E7D32),
                  ),
                ),
                Container(
                  width: 1,
                  height: 50,
                  color: colorScheme.outlineVariant,
                ),
                Expanded(
                  child: _buildBalanceDetail(
                    context,
                    icon: Icons.arrow_upward_rounded,
                    iconColor: const Color(0xFFEF4444),
                    iconBgColor: const Color(0xFFFEE2E2),
                    label: 'Bạn nợ',
                    amount: maskAmount('-450,000đ', hidden: hidden),
                    amountColor: const Color(0xFFEF4444),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceDetail(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String label,
    required String amount,
    required Color amountColor,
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
                Text(
                  amount,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: amountColor,
                  ),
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
                onTap: () {},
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
    final display = maskAmount(formatVndCompactSigned(myBalance), hidden: ref.watch(amountsHiddenProvider));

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
            if (group.myBalance != null) _buildGroupBalance(context, group.myBalance!),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
