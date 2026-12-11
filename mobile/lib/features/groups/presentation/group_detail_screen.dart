import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/repositories.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../../../core/offline/queue/outbox_store.dart';
import '../../../core/offline/widgets/provisional_label.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../../core/format/formatters.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/debouncer.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/shimmer.dart';
import '../../balances/presentation/balances_tab.dart';
import '../../balances/presentation/pending_banner.dart';
import '../../balances/presentation/settlement_detail_screen.dart';
import '../../balances/presentation/settlement_plan_screen.dart';
import '../../expenses/data/expenses_service.dart';
import '../../expenses/domain/debt_label.dart';
import '../../expenses/domain/expense_approval.dart';
import '../../expenses/presentation/approval_chip.dart';
import '../../expenses/presentation/expense_detail_sheet.dart';
import '../../expenses/presentation/pending_approval_banner.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../../recurring/presentation/debt_reminder_screen.dart';
import '../../notifications/domain/notification_models.dart';
import '../../recurring/data/recurring_service.dart';
import '../../recurring/domain/recurring_models.dart';
import '../../recurring/presentation/recurring_pending_banner.dart';
import '../../recurring/presentation/recurring_rules_screen.dart';
import '../../search/data/expense_search_service.dart';
import '../../search/presentation/expense_filter_sheet.dart';
import '../../sync/presentation/conflict_screen.dart';
import '../../sync/presentation/pending_change_sheet.dart';
import '../data/groups_service.dart';
import 'group_members_sheet.dart';
import 'group_settings_sheet.dart';
import 'join_requests_banner.dart';
import 'ledger_tab.dart';
import 'queued_expense_sheet.dart';

/// Màu vòng lặp cho avatar chữ cái đầu — không có ảnh đại diện thật cho mọi
/// thành viên nên tô màu ổn định theo vị trí trong danh sách.

class GroupDetailScreen extends ConsumerWidget {
  const GroupDetailScreen({required this.groupId, this.openExpenseId, this.openTarget, this.openTargetId, super.key});

  final String groupId;

  /// Mở từ thông báo khoản chi: có khoản này trong dữ liệu nhóm thì tự mở bảng chi tiết của nó.
  final String? openExpenseId;

  /// Mở từ thông báo khác: một giá trị [GroupOpenTarget] (+ [openTargetId] nếu cần) — tự mở màn con đó một lần.
  final String? openTarget;
  final String? openTargetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Mỗi lần mở nhóm: một lượt đồng bộ có đối chiếu số dư (giá trị không dùng).
    ref.watch(groupOpenRefreshProvider(groupId));
    final detail = ref.watch(groupDetailProvider(groupId));
    final group = detail.value;
    // Chưa đọc xong kho thì value cũng là null — không được coi là "chưa có dữ liệu".
    final storeLoaded = detail.hasValue;
    final deviceOffline = !ref.watch(deviceOnlineProvider);
    final serverDown = ref.watch(networkStatusProvider) == NetworkStatus.offline;
    final syncFailed = ref.watch(groupSyncMetaProvider(groupId)).value?.lastSyncFailed ?? false;
    final engine = ref.read(groupSyncEngineProvider);
    final page = pageColor(Theme.of(context).colorScheme);

    return Scaffold(
      backgroundColor: page,
      // AppBar nằm ở Scaffold ngoài để không cuộn theo danh sách bên dưới.
      appBar: AppBar(
        backgroundColor: page,
        title: Text(group?.name ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          // Nhóm ẩn (Sổ nợ): không đổi tên, không rời, không lưu trữ — backend cũng chặn.
          if (group != null && !group.isHidden)
            IconButton(
              tooltip: 'Cấu hình nhóm',
              icon: const Icon(Icons.settings_rounded),
              onPressed: () => showGroupSettingsSheet(
                context,
                group,
                onGroupChanged: () => engine.refresh(groupId),
                onGroupLeft: () {
                  engine.syncMyGroups();
                  Navigator.of(context).pop();
                },
              ),
            ),
        ],
        bottom: group == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: _MembersRow(group: group),
                ),
              ),
      ),
      body: group != null
          ? _OpenTargetOnce(
              group: group,
              target: openTarget,
              id: openTargetId,
              child: _GroupDetailBody(group: group, openExpenseId: openExpenseId),
            )
          : !storeLoaded
              ? const _GroupDetailSkeleton()
              : deviceOffline
                  ? const EmptyStateView(
                      message: 'Chưa có dữ liệu ngoại tuyến cho nhóm này. Cần kết nối mạng một lần để tải.',
                      icon: Icons.cloud_off_rounded,
                    )
                  : serverDown
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('Không kết nối được máy chủ. Vui lòng thử lại sau.'),
                              TextButton(
                                onPressed: () => engine.refresh(groupId, verify: true, force: true),
                                child: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        )
                      : syncFailed
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('Không tải được dữ liệu nhóm'),
                                  TextButton(
                                    onPressed: () => engine.refresh(groupId, verify: true, force: true),
                                    child: const Text('Thử lại'),
                                  ),
                                ],
                              ),
                            )
                          : const _GroupDetailSkeleton(),
    );
  }
}

/// Vào nhóm từ thông báo: dữ liệu nhóm có rồi thì mở màn con [target] đúng một lần (quay lại thì ở trang nhóm).
/// Mục không còn (kỳ định kỳ đã xử lý, không phải trưởng nhóm…) thì chỉ ở lại trang nhóm.
class _OpenTargetOnce extends ConsumerStatefulWidget {
  const _OpenTargetOnce({required this.group, required this.target, required this.id, required this.child});

  final GroupDetail group;
  final String? target;
  final String? id;
  final Widget child;

  @override
  ConsumerState<_OpenTargetOnce> createState() => _OpenTargetOnceState();
}

class _OpenTargetOnceState extends ConsumerState<_OpenTargetOnce> {
  @override
  void initState() {
    super.initState();
    if (widget.target != null) WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    if (!mounted) return;
    final group = widget.group;
    final id = widget.id;
    Future<void> push(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    switch (widget.target) {
      case GroupOpenTarget.settlement when id != null:
        await push(SettlementDetailScreen(group: group, settlementId: id));
      case GroupOpenTarget.settlementPlan:
        await push(SettlementPlanScreen(group: group));
      case GroupOpenTarget.joinRequests when group.isOwner:
        await showJoinRequestsSheet(context, group.id);
      case GroupOpenTarget.recurringRules:
        await push(RecurringRulesScreen(group: group));
      case GroupOpenTarget.recurringRun when id != null:
        // Provider autoDispose: giữ một listener tới khi có kết quả, kẻo bị huỷ giữa chừng.
        final sub = ref.listenManual(pendingRecurringRunsProvider.future, (_, __) {});
        List<PendingRecurringRun> runs;
        try {
          runs = await sub.read();
        } catch (_) {
          runs = const [];
        } finally {
          sub.close();
        }
        final run = runs.where((r) => r.id == id).firstOrNullSafe();
        if (run != null && mounted) await resolvePendingRecurringRun(context, ref, run);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Khung màn Chi tiết nhóm khi chưa có dữ liệu — khớp bố cục thật (thẻ tổng,
/// 2 nút, thanh tab, danh sách) để không bị "nhảy" bố cục lúc data về.
class _GroupDetailSkeleton extends StatelessWidget {
  const _GroupDetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          const Shimmer(child: SkeletonBox(width: double.infinity, height: 150, borderRadius: 20)),
          const SizedBox(height: 16),
          const Shimmer(
            child: Row(
              children: [
                Expanded(child: SkeletonBox(width: double.infinity, height: 40, borderRadius: 12)),
                SizedBox(width: 12),
                Expanded(child: SkeletonBox(width: double.infinity, height: 40, borderRadius: 12)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Shimmer(
            child: Row(
              children: [
                for (final w in [70.0, 60.0, 70.0, 70.0]) ...[
                  SkeletonBox(width: w, height: 16),
                  const SizedBox(width: 20),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < 3; i++) const SkeletonListTile(trailingWidth: 60),
        ],
      ),
    );
  }
}

class _GroupDetailBody extends ConsumerWidget {
  const _GroupDetailBody({required this.group, this.openExpenseId});

  final GroupDetail group;
  final String? openExpenseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final finance = ref.watch(groupFinanceProvider(group.id)).value;
    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    final myMemberId = group.members.where((m) => m.userId == myUserId).map((m) => m.id).firstOrNullSafe();

    // Thẻ tổng + nút thao tác cuộn đi khi kéo danh sách, thanh tab dính lại — trước đây phần đứng yên
    // chiếm gần nửa màn, danh sách chỉ còn chỗ cho ~3 khoản.
    return DefaultTabController(
      length: 3,
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Column(
                children: [
                  _SummaryCard(
                    colorScheme: colorScheme,
                    totalSpent: finance?.totalSpent,
                    myBalance: finance?.balanceOfUser(myUserId),
                    latestSpentAt: finance?.latestSpentAt,
                  ),
                  ProvisionalLabel(groupId: group.id),
                  PendingApprovalBanner(groupId: group.id, myMemberId: myMemberId),
                  PendingConfirmationBanner(
                    group: group,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => SettlementPlanScreen(group: group),
                    )),
                  ),
                  RecurringPendingBanner(groupId: group.id),
                  if (group.isOwner) JoinRequestsBanner(groupId: group.id),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      // Nhóm đã lưu trữ: máy chủ từ chối khoản chi mới — không mời người dùng thêm.
                      if (group.status != 'ARCHIVED') ...[
                        _ActionTile(
                          icon: Icons.add_rounded,
                          label: 'Thêm chi',
                          highlighted: true,
                          onTap: () => context.push('${AppRoute.createExpense}?groupId=${group.id}').then((result) {
                            if (result is ExpenseChangeResult) ref.read(groupSyncEngineProvider).refresh(group.id);
                          }),
                        ),
                        const SizedBox(width: 10),
                      ],
                      _ActionTile(
                        icon: Icons.qr_code_2_rounded,
                        label: 'Giải quyết nợ',
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => SettlementPlanScreen(group: group),
                        )),
                      ),
                      // Mọi thành viên nhắc được những người đang nợ chính mình (spec nhắc nợ cá nhân 2026-11-13).
                      const SizedBox(width: 10),
                      _ActionTile(
                        icon: Icons.notifications_none_rounded,
                        label: 'Nhắc nợ',
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => DebtReminderScreen(groupId: group.id, groupName: group.name),
                        )),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        // Thanh tab nằm đầu phần thân (không phải header dính dạng sliver): phần trên cuộn hết thì nó
        // tự sát mép trên mà không đè lên ô tìm kiếm — header dính dạng sliver chồng lên thân NestedScrollView.
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              // Thanh tab dạng phân đoạn: rãnh xám, tab đang chọn là viên trắng nổi lên.
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: TabBar(
                  // 3 tab chia đều cả chiều ngang; đệm nhỏ để "Khoản chi (123)" vẫn vừa máy hẹp.
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  labelColor: colorScheme.onSurface,
                  unselectedLabelColor: colorScheme.onSurfaceVariant,
                  labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerHeight: 0,
                  splashBorderRadius: BorderRadius.circular(9),
                  indicator: BoxDecoration(
                    color: cardColor(colorScheme),
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: [
                      BoxShadow(color: colorScheme.shadow.withValues(alpha: 0.08), blurRadius: 4, offset: const Offset(0, 1)),
                    ],
                  ),
                  tabs: [
                    Tab(
                      height: 32,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(finance != null ? 'Khoản chi (${finance.expenseCount})' : 'Khoản chi'),
                      ),
                    ),
                    const Tab(height: 32, text: 'Số dư'),
                    const Tab(height: 32, text: 'Nhật ký'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: TabBarView(
                children: [
                  _TransactionsTab(group: group, openExpenseId: openExpenseId),
                  BalancesTab(group: group),
                  LedgerTab(group: group),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nút thao tác dạng thẻ (cùng kiểu Trang chủ): nút chính tô màu chủ đạo, icon trong vòng tròn mờ; nút phụ là
/// thẻ trắng, icon màu chủ đạo trong ô vuông nhạt. Chiều cao cố định để 3 nút bằng nhau.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final brand = BrandColors.of(context);
    final fg = highlighted ? brand.onFill : colorScheme.onSurface;

    return Expanded(
      child: DecoratedBox(
        decoration: highlighted
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(color: brand.fill.withValues(alpha: 0.22), blurRadius: 12, offset: const Offset(0, 4))],
              )
            : cardDecoration(colorScheme),
        child: Material(
          color: highlighted ? brand.fill : cardColor(colorScheme),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 76,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: highlighted ? brand.onFill.withValues(alpha: 0.18) : tintColor(colorScheme),
                      shape: highlighted ? BoxShape.circle : BoxShape.rectangle,
                      borderRadius: highlighted ? null : BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: highlighted ? brand.onFill : colorScheme.primary, size: 18),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hàng avatar thành viên (chồng mí) + số lượng + trạng thái nhóm.
class _MembersRow extends StatelessWidget {
  const _MembersRow({required this.group});

  final GroupDetail group;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final shown = group.members.take(4).toList();
    final isArchived = group.status == 'ARCHIVED';

    // Bấm cả hàng (avatar + số thành viên) để xem đủ danh sách; trưởng nhóm xoá thành viên ở đó.
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => showGroupMembersSheet(context, group),
      child: Row(
        children: [
          SizedBox(
            width: shown.isEmpty ? 0 : 24.0 * (shown.length - 1) + 28,
            height: 28,
            child: Stack(
              children: [
                for (var i = 0; i < shown.length; i++)
                  Positioned(
                    left: i * 24.0,
                    child: _MemberAvatar(member: shown[i], index: i),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '${group.members.length} thành viên',
              style: TextStyle(color: colorScheme.onSurfaceVariant, fontWeight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: colorScheme.onSurfaceVariant),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isArchived ? colorScheme.surfaceContainerHighest : colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              isArchived ? 'Đã lưu trữ' : 'Đang diễn ra',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isArchived ? colorScheme.onSurfaceVariant : colorScheme.onPrimaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberAvatar extends StatelessWidget {
  const _MemberAvatar({required this.member, required this.index});

  final GroupMember member;
  final int index;

  @override
  Widget build(BuildContext context) {
    final initial = member.displayName.isEmpty ? '?' : member.displayName[0].toUpperCase();
    // Tông đậm của theme để đổi theo màu chủ đạo; chữ dùng màu "on" tương ứng cho đủ tương phản.
    final scheme = Theme.of(context).colorScheme;
    final (color, onColor) = switch (index % 3) {
      0 => (BrandColors.of(context).fill, BrandColors.of(context).onFill),
      1 => (scheme.secondary, scheme.onSecondary),
      _ => (scheme.tertiary, scheme.onTertiary),
    };
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(initial, style: TextStyle(color: onColor, fontSize: 12, fontWeight: FontWeight.bold)),
    );
  }
}

class _SummaryCard extends ConsumerWidget {
  const _SummaryCard({
    required this.colorScheme,
    required this.totalSpent,
    required this.myBalance,
    required this.latestSpentAt,
  });

  final ColorScheme colorScheme;

  /// null khi đang tải tổng — thẻ hiện "—".
  final String? totalSpent;

  /// Số dư của tôi trong nhóm, null khi đang tải — ẩn chip.
  final String? myBalance;

  /// null khi chưa có khoản chi nào — ẩn dòng "Gần nhất".
  final DateTime? latestSpentAt;

  /// Chữ trên chip: số tiền tôi phải trả / được nhận trong nhóm này — đủ từng đồng, vì là số cần trả.
  static String _myBalanceChipText(BigInt balance, {required bool hidden}) {
    if (balance == BigInt.zero) return 'Bạn đã cân bằng';
    final amount = maskAmount(formatVndForDisplay(balance.abs().toString()), hidden: hidden);
    return balance.isNegative ? 'Bạn phải trả $amount' : 'Bạn được nhận $amount';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = myBalance == null ? null : BigInt.parse(myBalance!);
    final hidden = ref.watch(amountsHiddenProvider);

    // Khối tô màu dùng đúng màu admin chọn (BrandColors); chữ trên đó đen/trắng theo độ sáng của màu.
    final brand = BrandColors.of(context);
    final onPrimary = brand.onFill;
    final muted = onPrimary.withValues(alpha: 0.85);

    // Gọn 2 dòng: trái là tổng chi, phải là phần của tôi + lần chi gần nhất — nhường chỗ cho danh sách bên dưới.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        // primaryContainer nhạt hơn primary rất nhiều (do Material 3 sinh nó
        // để làm nền, không phải để gradient) — dùng nó ở đây khiến nửa thẻ
        // nhạt dần và chữ trắng mất tương phản. Lerp về phía đen để cả hai
        // đầu gradient cùng "họ" độ đậm với primary, giữ chữ trắng luôn rõ.
        gradient: LinearGradient(
          colors: [brand.fill, Color.lerp(brand.fill, Colors.black, 0.2)!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tổng chi tiêu nhóm', style: TextStyle(color: muted, fontSize: 12)),
                Text(
                  totalSpent == null ? '—' : formatVndCompact(totalSpent!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: onPrimary, fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Flexible: máy hẹp / chữ to thì cột phải tự cắt thay vì đẩy tràn tổng chi.
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (balance != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: onPrimary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _myBalanceChipText(balance, hidden: hidden),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: onPrimary, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                if (latestSpentAt != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Gần nhất: ${formatActivityTime(latestSpentAt!)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: muted, fontSize: 11),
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

class _TransactionsTab extends ConsumerStatefulWidget {
  const _TransactionsTab({required this.group, this.openExpenseId});

  final GroupDetail group;
  final String? openExpenseId;

  @override
  ConsumerState<_TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends ConsumerState<_TransactionsTab> {
  static const _pageSize = 50;

  final _searchController = TextEditingController();
  final _debouncer = Debouncer();
  late final AppLifecycleListener _lifecycle;
  Timer? _pullTimer;

  ExpenseSearchFilter _filter = const ExpenseSearchFilter();
  late Stream<FilteredExpenses> _stream;
  int _visibleCount = _pageSize;
  bool _chipsCanScrollMore = false;
  bool _openedFromNotification = false;

  @override
  void initState() {
    super.initState();
    _stream = _watch();
    _startPullTimer();
    // Mục 7.14: pull 30 giây một lần khi màn khoản chi đang mở, dừng khi xuống nền.
    _lifecycle = AppLifecycleListener(onResume: _startPullTimer, onPause: _stopPullTimer);
  }

  @override
  void dispose() {
    _stopPullTimer();
    _lifecycle.dispose();
    _searchController.dispose();
    _debouncer.dispose();
    super.dispose();
  }

  Stream<FilteredExpenses> _watch() => ref.read(groupFinanceRepositoryProvider).watchExpenses(widget.group.id, _filter);

  void _setFilter(ExpenseSearchFilter next) => setState(() {
        _filter = next;
        _visibleCount = _pageSize;
        _stream = _watch();
      });

  void _startPullTimer() {
    _pullTimer?.cancel();
    _pullTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) {
        if (ref.read(networkStatusProvider) == NetworkStatus.offline) return;
        ref.read(groupSyncEngineProvider).refresh(widget.group.id);
      },
    );
  }

  void _stopPullTimer() {
    _pullTimer?.cancel();
    _pullTimer = null;
  }

  /// Cả danh sách đã nằm trong bộ nhớ; chỉ dựng dần từng 50 dòng để cuộn mượt. Nghe sự kiện cuộn
  /// thay cho ScrollController riêng — danh sách nằm trong NestedScrollView, gắn controller riêng
  /// là phần đầu màn hết cuộn theo.
  bool _maybeShowMore(ScrollNotification notification, int total) {
    if (notification.metrics.extentAfter < 200 && _visibleCount < total) {
      setState(() => _visibleCount += _pageSize);
    }
    return false;
  }

  void _onQueryChanged(String value) {
    _debouncer.run(() => _setFilter(_withQ(_filter, value.trim().isEmpty ? null : value.trim())));
  }

  Future<void> _openFilterSheet() async {
    final next = await showExpenseFilterSheet(context, initial: _filter, members: widget.group.members);
    if (next != null) _setFilter(next);
  }

  void _removeChip(String kind) {
    switch (kind) {
      case 'q':
        _searchController.clear();
        _setFilter(_withQ(_filter, null));
      case 'statuses':
        _setFilter(ExpenseSearchFilter(
          from: _filter.from,
          to: _filter.to,
          paidByMemberIds: _filter.paidByMemberIds,
          sharedByMemberIds: _filter.sharedByMemberIds,
          q: _filter.q,
        ));
      case 'paidBy':
        _setFilter(ExpenseSearchFilter(
          from: _filter.from,
          to: _filter.to,
          sharedByMemberIds: _filter.sharedByMemberIds,
          statuses: _filter.statuses,
          q: _filter.q,
        ));
      case 'sharedBy':
        _setFilter(ExpenseSearchFilter(
          from: _filter.from,
          to: _filter.to,
          paidByMemberIds: _filter.paidByMemberIds,
          statuses: _filter.statuses,
          q: _filter.q,
        ));
      case 'dateRange':
        _setFilter(ExpenseSearchFilter(
          paidByMemberIds: _filter.paidByMemberIds,
          sharedByMemberIds: _filter.sharedByMemberIds,
          statuses: _filter.statuses,
          q: _filter.q,
        ));
    }
  }

  void _clearAllFilters() {
    _searchController.clear();
    _setFilter(const ExpenseSearchFilter());
  }

  ExpenseSearchFilter _withQ(ExpenseSearchFilter base, String? q) {
    return ExpenseSearchFilter(
      from: base.from,
      to: base.to,
      paidByMemberIds: base.paidByMemberIds,
      sharedByMemberIds: base.sharedByMemberIds,
      statuses: base.statuses,
      q: q,
    );
  }

  String _memberName(String memberId) {
    final matches = widget.group.members.where((m) => m.id == memberId);
    return matches.isEmpty ? 'một thành viên' : matches.first.displayName;
  }

  List<(String kind, String label)> get _activeChips {
    final chips = <(String, String)>[];
    if (_filter.q != null && _filter.q!.isNotEmpty) chips.add(('q', 'Từ khóa: ${_filter.q}'));
    if (_filter.from != null || _filter.to != null) chips.add(('dateRange', 'Khoảng ngày'));
    if (_filter.statuses != null && _filter.statuses!.isNotEmpty) {
      final label = _filter.statuses!.map((s) => s == 'LOCKED' ? 'Đã khóa' : 'Đang mở').join(', ');
      chips.add(('statuses', 'Trạng thái: $label'));
    }
    if (_filter.paidByMemberIds.isNotEmpty) {
      chips.add(('paidBy', 'Người trả: ${_filter.paidByMemberIds.map(_memberName).join(', ')}'));
    }
    if (_filter.sharedByMemberIds.isNotEmpty) {
      chips.add(('sharedBy', 'Phải chịu: ${_filter.sharedByMemberIds.map(_memberName).join(', ')}'));
    }
    return chips;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final chips = _activeChips;

    return StreamBuilder<FilteredExpenses>(
      stream: _stream,
      builder: (context, snapshot) {
        final data = snapshot.data;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('expense-search-field'),
                      controller: _searchController,
                      onChanged: _onQueryChanged,
                      decoration: const InputDecoration(
                        hintText: 'Tìm theo mô tả...',
                        prefixIcon: Icon(Icons.search_rounded),
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('expense-search-filter-button'),
                    tooltip: 'Bộ lọc',
                    icon: const Icon(Icons.tune_rounded),
                    onPressed: _openFilterSheet,
                  ),
                ],
              ),
            ),
            if (chips.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
                child: SizedBox(
                  height: 40,
                  child: Row(
                    children: [
                      // "Xóa tất cả" nằm NGOÀI vùng cuộn ngang bên dưới — luôn ở vị
                      // trí cố định, không bị kéo mất khi dải chip dài.
                      Expanded(
                        child: NotificationListener<ScrollMetricsNotification>(
                          onNotification: (notification) {
                            final canScrollMore = notification.metrics.extentAfter > 0;
                            if (canScrollMore != _chipsCanScrollMore) {
                              // Đổi state ngay trong lúc layout sẽ lỗi "setState
                              // during build" — dời sang post-frame.
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) setState(() => _chipsCanScrollMore = canScrollMore);
                              });
                            }
                            return false;
                          },
                          child: ShaderMask(
                            shaderCallback: (bounds) => const LinearGradient(
                              colors: [Colors.black, Colors.black, Colors.transparent],
                              stops: [0.0, 0.82, 1.0],
                            ).createShader(bounds),
                            // dst = bỏ qua gradient, hiện nguyên vẹn — chỉ làm mờ
                            // mép phải khi THẬT SỰ còn chip chưa cuộn tới.
                            blendMode: _chipsCanScrollMore ? BlendMode.dstIn : BlendMode.dst,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final chip in chips) ...[
                                    Chip(
                                      key: Key('chip-${chip.$1}'),
                                      // maxWidth chặn 1 chip tự nó đã dài hơn cả
                                      // vùng cuộn khi filter liệt kê nhiều người.
                                      label: ConstrainedBox(
                                        constraints: const BoxConstraints(maxWidth: 220),
                                        child: Text(chip.$2, overflow: TextOverflow.ellipsis),
                                      ),
                                      onDeleted: () => _removeChip(chip.$1),
                                      deleteIcon: const Icon(Icons.close, size: 16),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      TextButton(
                        key: const Key('expense-filter-clear-all'),
                        onPressed: _clearAllFilters,
                        child: const Text('Xóa tất cả'),
                      ),
                    ],
                  ),
                ),
              ),
            // Không lọc thì tổng này trùng thẻ tổng phía trên; đang lọc thì nó là tổng của phần đang xem.
            if (!_filter.isEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Đang lọc: ${data?.totalCount ?? 0} khoản',
                      style: TextStyle(color: colorScheme.onSurfaceVariant),
                    ),
                    MoneyText(data?.totalAmount ?? '0',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ],
                ),
              ),
              const Divider(height: 1),
            ] else
              const SizedBox(height: 4),
            Expanded(child: _buildList(data)),
          ],
        );
      },
    );
  }

  Widget _buildList(FilteredExpenses? data) {
    if (data == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [for (var i = 0; i < 4; i++) const SkeletonListTile(trailingWidth: 60)],
      );
    }
    if (data.items.isEmpty) {
      return EmptyStateView(
        message: _filter.isEmpty ? 'Nhóm chưa có khoản chi nào' : 'Không tìm thấy khoản chi nào khớp',
        icon: _filter.isEmpty ? Icons.inbox_outlined : Icons.search_off_rounded,
        // Cùng đường đi với nút "Thêm chi" phía trên.
        actionLabel: _filter.isEmpty && widget.group.status != 'ARCHIVED' ? 'Thêm khoản chi đầu tiên' : null,
        onAction: () => context.push('${AppRoute.createExpense}?groupId=${widget.group.id}').then((result) {
          if (result is ExpenseChangeResult) ref.read(groupSyncEngineProvider).refresh(widget.group.id);
        }),
      );
    }

    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    final myMemberId = widget.group.members.where((m) => m.userId == myUserId).map((m) => m.id).firstOrNullSafe();

    // Mở từ thông báo: khoản chi có thể chưa về máy (lượt đồng bộ khi mở nhóm còn đang chạy) — đợi tới khi
    // nó xuất hiện trong danh sách thì mở đúng một lần, cùng đường đi như khi chạm vào dòng đó.
    final openId = widget.openExpenseId;
    if (openId != null && !_openedFromNotification) {
      final target = data.items.where((e) => e.summary.id == openId).firstOrNullSafe();
      if (target != null) {
        _openedFromNotification = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _expenseTapAction(context,
              group: widget.group, expense: target, myMemberId: myMemberId, myUserId: myUserId)();
        });
      }
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (n) => _maybeShowMore(n, data.items.length),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          for (final item in data.items.take(_visibleCount))
            _ExpenseRow(
              group: widget.group,
              expense: item,
              myMemberId: myMemberId,
              myUserId: myUserId,
            ),
        ],
      ),
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? firstOrNullSafe() => isEmpty ? null : first;
}

/// Chạm một khoản chi (hoặc mở từ thông báo) thì mở gì. Khoản tạo chưa lên máy chủ → sheet G3-7; xung đột →
/// màn xung đột; sửa/xóa đang chờ → sheet G3-8; còn lại → bảng chi tiết (ai trả, phần chia, mô tả, hóa đơn;
/// nút Sửa nằm trong đó).
VoidCallback _expenseTapAction(
  BuildContext context, {
  required GroupDetail group,
  required CachedExpense expense,
  required String? myMemberId,
  required String? myUserId,
}) {
  final item = expense.summary;
  final state = expense.syncState;
  final op = expense.op;
  final queuedCreate = op?.op == OutboxOp.createExpense;
  // QT-06: chỉ người tạo mới sửa được. Sửa được cả khi ngoại tuyến — thay đổi vào hàng đợi (spec G3-8).
  final canEdit = myUserId != null &&
      item.createdByUserId == myUserId &&
      !queuedCreate &&
      (state == SyncState.synced || state == SyncState.pending);
  return switch (state) {
    _ when queuedCreate => () => showQueuedExpenseSheet(context, groupId: group.id, expense: expense),
    SyncState.conflict => () =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ConflictScreen(localId: op!.localId))),
    SyncState.pending || SyncState.sending || SyncState.pendingDelete => () => showPendingChangeSheet(context, op: op!),
    _ => () => showExpenseDetailSheet(
          context,
          group: group,
          expense: expense,
          myMemberId: myMemberId,
          onEdit: canEdit && item.status != 'LOCKED'
              ? () => context.push('${AppRoute.createExpense}?groupId=${group.id}&expenseId=${item.id}')
              : null,
        ),
  };
}

class _ExpenseRow extends ConsumerWidget {
  const _ExpenseRow({
    required this.group,
    required this.expense,
    required this.myMemberId,
    required this.myUserId,
  });

  final GroupDetail group;
  final CachedExpense expense;
  final String? myMemberId;
  final String? myUserId;

  ExpenseSummary get item => expense.summary;

  String _memberName(String memberId) {
    final matches = group.members.where((m) => m.id == memberId);
    return matches.isEmpty ? 'Một thành viên' : matches.first.displayName;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final hidden = ref.watch(amountsHiddenProvider);

    final myShareEntry = item.shares.where((s) => s.groupMemberId == myMemberId);
    final myShare = myShareEntry.isEmpty ? null : myShareEntry.first.amount;
    final myNet = myMemberId == null
        ? null
        : myNetForExpense(amIPayer: item.paidByMemberId == myMemberId, amount: item.amount, myShare: myShare);
    final state = expense.syncState;
    final dead = state == SyncState.dead;
    final conflict = state == SyncState.conflict;
    final struck = dead || state == SyncState.pendingDelete;
    final onTap =
        _expenseTapAction(context, group: group, expense: expense, myMemberId: myMemberId, myUserId: myUserId);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: cardDecoration(colorScheme).copyWith(
          border: dead || conflict ? Border.all(color: colorScheme.error) : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration:
                  BoxDecoration(color: colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.receipt_long_rounded, color: colorScheme.primary),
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
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      // Có hóa đơn: chỉ báo nhỏ cạnh tên — ảnh xem trong bảng chi tiết.
                      if (expense.receiptUrl != null) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.image_outlined,
                            size: 14, color: colorScheme.onSurfaceVariant, semanticLabel: 'Có hóa đơn'),
                      ],
                      // "Đang mở" là trạng thái bình thường của mọi khoản — chỉ hiện chip khi khác thường.
                      if (state != SyncState.synced) ...[
                        const SizedBox(width: 6),
                        SyncChip(state: state),
                      ] else if (item.status == 'LOCKED') ...[
                        const SizedBox(width: 6),
                        const _LockedChip(),
                      ] else if (awaitingApprovalStatuses.contains(item.status)) ...[
                        const SizedBox(width: 6),
                        ApprovalChip(expense: item, myMemberId: myMemberId),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_memberName(item.paidByMemberId)} trả · ${formatActivityTime(item.spentAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Tổng khoản chi: trung tính, không dấu — để tách khỏi phần ròng của bạn bên dưới.
                Text(
                  formatVndForDisplay(item.amount),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                    decoration: struck ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 2),
                if (myNet != null)
                  Text(
                    '${maskAmount(formatVndSigned(myNet.amount), hidden: hidden)} · ${myNet.label}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: BigInt.parse(myNet.amount).isNegative ? colorScheme.error : colorScheme.primary,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Nhãn trạng thái đồng bộ của một khoản ("Chờ đồng bộ", "Đang gửi…", …) — dùng chung với tab Chi riêng.
class SyncChip extends StatelessWidget {
  const SyncChip({required this.state, super.key});

  final SyncState state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, label, color) = switch (state) {
      SyncState.sending => (Icons.sync_rounded, 'Đang gửi…', scheme.onSurfaceVariant),
      SyncState.dead => (Icons.error_outline_rounded, 'Chưa lưu được lên máy chủ', scheme.error),
      SyncState.pendingDelete => (Icons.delete_outline_rounded, 'Chờ xóa', scheme.onSurfaceVariant),
      SyncState.conflict => (Icons.warning_amber_rounded, 'Xung đột', scheme.error),
      _ => (Icons.schedule_rounded, 'Chờ đồng bộ', scheme.onSurfaceVariant),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 3),
        Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }
}

class _LockedChip extends StatelessWidget {
  const _LockedChip();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline_rounded, size: 10, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: 3),
          Text(
            'Đã khóa',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
