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
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/amount_visibility_button.dart';
import '../../../core/widgets/shimmer.dart';
import '../../groups/data/groups_service.dart';
import '../../groups/presentation/create_group_screen.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../domain/balance_summary.dart';

/// Màn hình Home chính — hiển thị tổng quan chi tiêu nhóm.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

/// Nền trang hơi xám, thẻ trắng nổi lên trên — lấy từ bảng màu của theme (giao diện tối đảo lại cho thẻ sáng hơn nền).
Color _pageColor(ColorScheme c) => c.brightness == Brightness.light ? c.surfaceContainerLow : c.surface;
Color _cardColor(ColorScheme c) => c.brightness == Brightness.light ? c.surfaceContainerLowest : c.surfaceContainer;

BoxDecoration _cardDecoration(ColorScheme c, {double radius = 16}) => BoxDecoration(
      color: _cardColor(c),
      borderRadius: BorderRadius.circular(radius),
      boxShadow: [BoxShadow(color: c.shadow.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 2))],
    );

/// Nền nhạt cho ô icon/avatar trên thẻ trắng: màu chủ đạo pha mờ (primaryContainer của bảng fidelity gần trùng màu đậm).
Color _tint(ColorScheme c) => c.primary.withValues(alpha: 0.12);

/// Lời chào theo giờ trong ngày.
String greetingFor(DateTime now) => switch (now.hour) {
      < 11 => 'Chào buổi sáng,',
      < 13 => 'Chào buổi trưa,',
      < 18 => 'Chào buổi chiều,',
      _ => 'Chào buổi tối,',
    };

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _pageColor(Theme.of(context).colorScheme),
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
    final online = ref.watch(connectivityStateProvider) == ConnectivityState.online;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Row(
        children: [
          // Chấm nhỏ ở góc avatar: còn kết nối máy chủ hay không (cùng nguồn với nhãn đồng bộ).
          Stack(
            children: [
              CircleAvatar(
                radius: 24,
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
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(
                    color: online ? BrandColors.of(context).fill : colorScheme.outline,
                    shape: BoxShape.circle,
                    border: Border.all(color: _pageColor(colorScheme), width: 2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  greetingFor(DateTime.now()),
                  style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                if (profile == null)
                  const Shimmer(child: SkeletonBox(width: 140, height: 18))
                else
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: colorScheme.onSurface),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Chuông đặt trong ô vuông bo góc nền trắng như các thẻ.
          Container(
            decoration: _cardDecoration(colorScheme, radius: 14),
            child: const NotificationBell(),
          ),
        ],
      ),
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
    final hidden = ref.watch(amountsHiddenProvider);
    final groups = ref.watch(myGroupsProvider).value;
    final summary = groups == null ? null : summarizeBalances(groups, balanceOf: _myBalanceOf);
    // null = danh sách nhóm chưa tải xong (khung shimmer); '—' = có nhóm chưa có số dư, không đoán số.
    String? show(BigInt Function(BalanceSummary s) pick) => groups == null
        ? null
        : summary == null
            ? '—'
            : formatVndSigned(pick(summary).toString());
    // Thẻ tô đúng màu chủ đạo admin chọn (BrandColors.fill), chữ trên thẻ là onFill (đen/trắng tự chọn theo
    // tương phản) — nên màu pastel hay màu đậm đều đọc được. Chiều tăng/giảm đã nằm ở dấu +/− của số.
    final brand = BrandColors.of(context);
    final onFill = brand.onFill;
    final net = summary?.net;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [brand.fill, Color.lerp(brand.fill, Colors.black, 0.18)!],
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(color: brand.fill.withValues(alpha: 0.22), blurRadius: 16, offset: const Offset(0, 4)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
                            color: onFill.withValues(alpha: 0.85),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      AmountVisibilityButton(color: onFill.withValues(alpha: 0.85), size: 18),
                    ],
                  ),
                ),
                _SyncBadge(onColor: onFill),
              ],
            ),
            const SizedBox(height: 14),
            _amount(
              show((s) => s.net),
              hidden: hidden,
              style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: onFill),
              skeletonWidth: 160,
              skeletonHeight: 34,
            ),
            if (net == BigInt.zero)
              Text('Đã cân bằng', style: TextStyle(fontSize: 12, color: onFill.withValues(alpha: 0.8))),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _buildBalanceDetail(
                    context,
                    icon: Icons.arrow_downward_rounded,
                    iconBgColor: onFill.withValues(alpha: 0.16),
                    label: 'Cần nhận',
                    amount: show((s) => s.receivable),
                    hidden: hidden,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildBalanceDetail(
                    context,
                    icon: Icons.arrow_upward_rounded,
                    // Ô "Bạn nợ" ửng đỏ nhẹ để phân biệt với "Cần nhận" ngay trên nền màu chủ đạo.
                    iconBgColor: const Color(0xFFFEE2E2),
                    iconColor: const Color(0xFFDC2626),
                    label: 'Bạn nợ',
                    amount: show((s) => -s.payable),
                    hidden: hidden,
                    onTap: () => context.push(AppRoute.payables),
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

  /// Ô con trong thẻ số dư: nền trong mờ trên màu chủ đạo, icon trong ô vuông nhỏ.
  Widget _buildBalanceDetail(
    BuildContext context, {
    required IconData icon,
    required Color iconBgColor,
    Color? iconColor,
    required String label,
    required String? amount,
    required bool hidden,
    VoidCallback? onTap,
  }) {
    final onFill = BrandColors.of(context).onFill;
    return Material(
      color: onFill.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: iconBgColor, borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, color: iconColor ?? onFill, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: onFill.withValues(alpha: 0.8), fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: _amount(
                        amount,
                        hidden: hidden,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: onFill),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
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
                isHighlighted: true,
                onTap: () => context.push(AppRoute.createExpense),
              ),
              const SizedBox(width: 12),
              _buildActionButton(
                context,
                icon: Icons.group_add_rounded,
                label: 'Tạo nhóm',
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
    required bool isHighlighted,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final brand = BrandColors.of(context);
    // Nút chính tô màu chủ đạo; nút phụ là thẻ trắng, icon màu chủ đạo trong ô vuông nhạt.
    final bg = isHighlighted ? brand.fill : _cardColor(colorScheme);
    final fg = isHighlighted ? brand.onFill : colorScheme.onSurface;
    final iconFg = isHighlighted ? brand.onFill : colorScheme.primary;
    final iconBg = isHighlighted ? brand.onFill.withValues(alpha: 0.16) : _tint(colorScheme);
    return Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: isHighlighted ? brand.fill.withValues(alpha: 0.22) : colorScheme.shadow.withValues(alpha: 0.05),
              blurRadius: isHighlighted ? 12 : 10,
              offset: Offset(0, isHighlighted ? 4 : 2),
            ),
          ],
        ),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
              child: Column(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
                    child: Icon(icon, color: iconFg, size: 22),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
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
      decoration: _cardDecoration(colorScheme, radius: 18),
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

    // Material trong DecoratedBox: hiệu ứng chạm vẽ trên nền thẻ (InkWell bọc ngoài Container thì bị nền che mất).
    return DecoratedBox(
      decoration: _cardDecoration(colorScheme, radius: 18),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => context.push('${AppRoute.groups}/${group.id}'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Group icon
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: _tint(colorScheme),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      initial,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: colorScheme.primary),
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
        ),
      ),
    );
  }
}

/// Nhãn đồng bộ trên thẻ số dư (spec 2026-11-14 Mục 5.3): ngoại tuyến → cần xử lý → chờ gửi → đã đồng bộ.
/// Bấm mở màn Trạng thái đồng bộ.
/// Nằm trên thẻ màu chủ đạo: trạng thái bình thường/ngoại tuyến dùng nền trong mờ theo [onColor]; trạng thái
/// cần chú ý (chờ gửi, cần xử lý) giữ nền vàng/đỏ nhạt để nổi bật.
class _SyncBadge extends ConsumerWidget {
  const _SyncBadge({required this.onColor});

  final Color onColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;
    final snapshot = ref.watch(outboxSnapshotProvider).value;
    final urgent = snapshot?.needsAction.length ?? 0;
    final waiting = snapshot?.total ?? 0;
    final (icon, label, fg, bg) = offline
        ? (Icons.cloud_off_rounded, 'Ngoại tuyến', onColor, onColor.withValues(alpha: 0.16))
        : urgent > 0
            ? (Icons.sync_problem_rounded, '$urgent cần xử lý', const Color(0xFFB91C1C), const Color(0xFFFEE2E2))
            : waiting > 0
                ? (Icons.sync_rounded, '$waiting chờ đồng bộ', const Color(0xFFB45309), const Color(0xFFFEF3C7))
                : (Icons.check_circle, 'Đã đồng bộ', onColor, onColor.withValues(alpha: 0.16));
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => context.push(AppRoute.syncStatus),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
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
