import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/debouncer.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/shimmer.dart';
import '../../expenses/data/expenses_service.dart';
import '../../expenses/domain/debt_label.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../../search/data/expense_search_service.dart';
import '../../search/presentation/expense_filter_sheet.dart';
import '../data/groups_service.dart';
import 'group_settings_sheet.dart';
import 'ledger_tab.dart';

final _groupDetailProvider = FutureProvider.autoDispose.family<GroupDetail, String>(
  (ref, groupId) => ref.watch(groupsServiceProvider).getDetail(groupId),
);

/// Kênh báo "vừa tạo/sửa xong 1 khoản chi" từ màn tạo/sửa (ngoài shell) về lại
/// tab Khoản chi — mang thẳng dữ liệu trả về từ API tạo/sửa, để tab chèn/cập
/// nhật ngay trong danh sách đang có, không cần gọi lại API danh sách.
final _expenseChangeEventProvider = StateProvider.family<ExpenseChangeResult?, String>((ref, groupId) => null);

/// Tổng số khoản chi của nhóm — `_TransactionsTab` ghi vào đây sau khi tải
/// trang đầu, để nhãn tab "Khoản chi" hiện được số lượng dù TabBar được dựng
/// ở `_GroupDetailBody`, không nằm trong cùng widget với danh sách.
final _expenseTotalProvider = StateProvider.family<int?, String>((ref, groupId) => null);

/// Màu vòng lặp cho avatar chữ cái đầu — không có ảnh đại diện thật cho mọi
/// thành viên nên tô màu ổn định theo vị trí trong danh sách.
const _avatarColors = [Color(0xFFEC407A), Color(0xFF5C6BC0), Color(0xFFFFA726), Color(0xFF26A69A), Color(0xFF8D6E63)];

// Thẻ tổng chi tiêu (_SummaryCard) chưa có API tổng hợp riêng, vẫn dùng số
// liệu minh họa tạm — khác với danh sách khoản chi bên dưới đã là dữ liệu
// thật (TODO(balances): thay bằng API tổng hợp khi tab Số dư được xây).
/// Tổng chi tiêu của nhóm (MoneyString) từ GET /groups/:id/expenses/total.
final _groupTotalSpentProvider = FutureProvider.autoDispose.family<String, String>(
  (ref, groupId) => ref.watch(expensesServiceProvider).getTotalSpent(groupId),
);

/// Số dư của tôi trong nhóm (MoneyString có dấu): dương = nhóm nợ tôi, âm = tôi nợ nhóm.
final _myBalanceProvider = FutureProvider.autoDispose.family<String, String>((ref, groupId) async {
  final me = await ref.watch(userProfileNotifierProvider.future);
  return ref.watch(groupsServiceProvider).getMyBalance(groupId, me.id);
});

/// Thời điểm của khoản chi gần nhất — lấy từ trang đầu danh sách (backend sắp theo spentAt giảm dần).
final _latestSpentAtProvider = FutureProvider.autoDispose.family<DateTime?, String>((ref, groupId) async {
  final page = await ref.watch(expensesServiceProvider).listExpenses(groupId);
  return page.items.isEmpty ? null : page.items.first.spentAt;
});

class GroupDetailScreen extends ConsumerWidget {
  const GroupDetailScreen({required this.groupId, super.key});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupAsync = ref.watch(_groupDetailProvider(groupId));
    final group = groupAsync.value;

    return Scaffold(
      // AppBar nằm ở Scaffold ngoài (không phải SliverAppBar bên trong 1
      // NestedScrollView) để nó luôn đứng yên — trước đây dùng
      // NestedScrollView, các tab Khoản chi/Nhật ký cuộn danh sách của mình
      // sẽ kéo theo cả phần đầu (tên nhóm, thành viên, thẻ tổng, 2 nút, tab
      // bar) làm mất tầm nhìn. Giờ chỉ TabBarView bên trong mới cuộn.
      appBar: AppBar(
        title: Text(group?.name ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (group != null)
            IconButton(
              tooltip: 'Cấu hình nhóm',
              icon: const Icon(Icons.settings_rounded),
              onPressed: () => showGroupSettingsSheet(
                context,
                group,
                onGroupChanged: () => ref.invalidate(_groupDetailProvider(groupId)),
                onGroupLeft: () => Navigator.of(context).pop(),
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
      body: AsyncValueView(
        value: groupAsync,
        onRetry: () => ref.invalidate(_groupDetailProvider(groupId)),
        loading: (context) => const _GroupDetailSkeleton(),
        data: (group) => _GroupDetailBody(group: group),
      ),
    );
  }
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
  const _GroupDetailBody({required this.group});

  final GroupDetail group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final expenseTotal = ref.watch(_expenseTotalProvider(group.id));

    // Khi tab Khoản chi chèn/sửa một khoản chi, tổng cũ không còn đúng — tải lại từ API.
    ref.listen(_expenseChangeEventProvider(group.id), (previous, next) {
      if (next != null) ref.invalidate(_groupTotalSpentProvider(group.id));
    });

    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              children: [
                _SummaryCard(
                  colorScheme: colorScheme,
                  totalSpent: ref.watch(_groupTotalSpentProvider(group.id)).value,
                  myBalance: ref.watch(_myBalanceProvider(group.id)).value,
                  latestSpentAt: ref.watch(_latestSpentAtProvider(group.id)).value,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _ActionTile(
                      icon: Icons.add_rounded,
                      label: 'Thêm chi',
                      style: _ActionTileStyle.filled,
                      onTap: () => context.push('${AppRoute.createExpense}?groupId=${group.id}').then((result) {
                        if (result is ExpenseChangeResult) {
                          ref.read(_expenseChangeEventProvider(group.id).notifier).state = result;
                        }
                      }),
                    ),
                    const SizedBox(width: 10),
                    _ActionTile(
                      icon: Icons.qr_code_2_rounded,
                      label: 'Giải quyết nợ',
                      style: _ActionTileStyle.tinted,
                      onTap: () => _comingSoon(context),
                    ),
                    const SizedBox(width: 10),
                    _ActionTile(
                      icon: Icons.notifications_none_rounded,
                      label: 'Nhắc nợ',
                      style: _ActionTileStyle.outlined,
                      onTap: () => _comingSoon(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 14),
                  labelColor: colorScheme.primary,
                  unselectedLabelColor: colorScheme.onSurfaceVariant,
                  indicatorColor: colorScheme.primary,
                  tabs: [
                    Tab(text: expenseTotal != null ? 'Khoản chi ($expenseTotal)' : 'Khoản chi'),
                    const Tab(text: 'Số dư'),
                    const Tab(text: 'Thống kê'),
                    const Tab(text: 'Nhật ký'),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _TransactionsTab(group: group),
                const Center(child: Text('Sắp ra mắt')),
                const Center(child: Text('Sắp ra mắt')),
                LedgerTab(group: group),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _comingSoon(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tính năng đang được phát triển')));
  }
}

enum _ActionTileStyle { filled, tinted, outlined }

/// Nút thao tác dạng thẻ: icon phía trên, nhãn bên dưới, chiều cao cố định để 3 nút bằng nhau.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.style,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final _ActionTileStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final (Color background, Color foreground, Color border) = switch (style) {
      _ActionTileStyle.filled => (colorScheme.primary, colorScheme.onPrimary, colorScheme.primary),
      _ActionTileStyle.tinted => (
          colorScheme.primary.withValues(alpha: 0.08),
          colorScheme.primary,
          colorScheme.primary.withValues(alpha: 0.25),
        ),
      _ActionTileStyle.outlined => (colorScheme.surface, colorScheme.onSurface, colorScheme.outlineVariant),
    };

    return Expanded(
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 68,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: foreground, size: 22),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: TextStyle(color: foreground, fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ],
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

    return Row(
      children: [
        SizedBox(
          width: shown.isEmpty ? 0 : 24.0 * (shown.length - 1) + 28,
          height: 28,
          child: Stack(
            children: [
              for (var i = 0; i < shown.length; i++)
                Positioned(
                  left: i * 24.0,
                  child: _MemberAvatar(member: shown[i], color: _avatarColors[i % _avatarColors.length]),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${group.members.length} thành viên',
            style: TextStyle(color: colorScheme.onSurfaceVariant, fontWeight: FontWeight.w500),
            overflow: TextOverflow.ellipsis,
          ),
        ),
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
    );
  }
}

class _MemberAvatar extends StatelessWidget {
  const _MemberAvatar({required this.member, required this.color});

  final GroupMember member;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final initial = member.displayName.isEmpty ? '?' : member.displayName[0].toUpperCase();
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(initial, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
    );
  }
}

class _SummaryCard extends StatelessWidget {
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

  /// Chữ trên chip: số tiền tôi phải trả / được nhận trong nhóm này, đổi sang nghìn cho gọn.
  static String _myBalanceChipText(BigInt balance) {
    if (balance == BigInt.zero) return 'Bạn đã cân bằng';
    final amount = formatVndCompact(balance.abs().toString());
    return balance.isNegative ? 'Bạn phải trả $amount' : 'Bạn được nhận $amount';
  }

  @override
  Widget build(BuildContext context) {
    final balance = myBalance == null ? null : BigInt.parse(myBalance!);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        // primaryContainer nhạt hơn primary rất nhiều (do Material 3 sinh nó
        // để làm nền, không phải để gradient) — dùng nó ở đây khiến nửa thẻ
        // nhạt dần và chữ trắng mất tương phản. Lerp về phía đen để cả hai
        // đầu gradient cùng "họ" độ đậm với primary, giữ chữ trắng luôn rõ.
        gradient: LinearGradient(
          colors: [colorScheme.primary, Color.lerp(colorScheme.primary, Colors.black, 0.35)!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'TỔNG CHI TIÊU NHÓM',
                style: TextStyle(color: colorScheme.onPrimary.withValues(alpha: 0.85), fontSize: 12, letterSpacing: 0.5),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colorScheme.onPrimary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('VND', style: TextStyle(color: colorScheme.onPrimary, fontSize: 10, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            totalSpent == null ? '—' : formatVndForDisplay(totalSpent!),
            style: TextStyle(color: colorScheme.onPrimary, fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (latestSpentAt != null)
                Row(
                  children: [
                    Icon(Icons.schedule_rounded, size: 14, color: colorScheme.onPrimary.withValues(alpha: 0.85)),
                    const SizedBox(width: 4),
                    Text(
                      'Gần nhất: ${formatActivityTime(latestSpentAt!)}',
                      style: TextStyle(color: colorScheme.onPrimary.withValues(alpha: 0.85), fontSize: 12),
                    ),
                  ],
                ),
              if (balance != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: colorScheme.onPrimary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _myBalanceChipText(balance),
                    style: TextStyle(color: colorScheme.onPrimary, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TransactionsTab extends ConsumerStatefulWidget {
  const _TransactionsTab({required this.group});

  final GroupDetail group;

  @override
  ConsumerState<_TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends ConsumerState<_TransactionsTab> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _debouncer = Debouncer();

  ExpenseSearchFilter _filter = const ExpenseSearchFilter();
  final List<ExpenseSummary> _items = [];
  String? _nextCursor;
  String _totalAmount = '0';
  int _totalCount = 0;
  bool _isLoadingFirstPage = true;
  bool _isLoadingMore = false;
  Object? _firstPageError;

  /// true khi dải chip filter còn nội dung chưa cuộn tới — điều khiển việc
  /// hiện/ẩn dải mờ ở mép phải để báo cho người dùng biết còn chip nữa.
  bool _chipsCanScrollMore = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_maybeLoadMore);
    _search();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _debouncer.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _isLoadingFirstPage = true;
      _firstPageError = null;
    });
    try {
      final result = await ref.read(expenseSearchServiceProvider).search(widget.group.id, _filter);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(result.items);
        _nextCursor = result.nextCursor;
        _totalAmount = result.totalAmount;
        _totalCount = result.totalCount;
      });
      ref.read(_expenseTotalProvider(widget.group.id).notifier).state = result.totalCount;
    } on Object catch (e) {
      if (mounted) setState(() => _firstPageError = e);
    } finally {
      if (mounted) setState(() => _isLoadingFirstPage = false);
    }
  }

  void _maybeLoadMore() {
    if (_nextCursor == null || _isLoadingMore) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      _loadNextPage();
    }
  }

  Future<void> _loadNextPage() async {
    setState(() => _isLoadingMore = true);
    try {
      final result = await ref
          .read(expenseSearchServiceProvider)
          .search(widget.group.id, _filter, cursor: _nextCursor);
      if (!mounted) return;
      setState(() {
        _items.addAll(result.items);
        _nextCursor = result.nextCursor;
      });
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppFailure.fromDio(e).message ?? 'Không tải thêm được khoản chi')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _onQueryChanged(String value) {
    _debouncer.run(() {
      setState(() => _filter = _withQ(_filter, value.trim().isEmpty ? null : value.trim()));
      _search();
    });
  }

  Future<void> _openFilterSheet() async {
    final next = await showExpenseFilterSheet(context, initial: _filter, members: widget.group.members);
    if (next == null) return;
    setState(() => _filter = next);
    _search();
  }

  void _removeChip(String kind) {
    setState(() {
      switch (kind) {
        case 'q':
          _searchController.clear();
          _filter = _withQ(_filter, null);
        case 'statuses':
          _filter = ExpenseSearchFilter(
            from: _filter.from,
            to: _filter.to,
            paidByMemberIds: _filter.paidByMemberIds,
            sharedByMemberIds: _filter.sharedByMemberIds,
            q: _filter.q,
          );
        case 'paidBy':
          _filter = ExpenseSearchFilter(
            from: _filter.from,
            to: _filter.to,
            sharedByMemberIds: _filter.sharedByMemberIds,
            statuses: _filter.statuses,
            q: _filter.q,
          );
        case 'sharedBy':
          _filter = ExpenseSearchFilter(
            from: _filter.from,
            to: _filter.to,
            paidByMemberIds: _filter.paidByMemberIds,
            statuses: _filter.statuses,
            q: _filter.q,
          );
        case 'dateRange':
          _filter = ExpenseSearchFilter(
            paidByMemberIds: _filter.paidByMemberIds,
            sharedByMemberIds: _filter.sharedByMemberIds,
            statuses: _filter.statuses,
            q: _filter.q,
          );
      }
    });
    _search();
  }

  void _clearAllFilters() {
    _searchController.clear();
    setState(() => _filter = const ExpenseSearchFilter());
    _search();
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

    // Nơi tạo/sửa khoản chi (nút "Thêm khoản chi", FAB, nút sửa từng dòng) báo
    // về qua kênh này kèm luôn dữ liệu khoản chi vừa đổi — chèn/cập nhật thẳng
    // vào `_items`, không gọi lại API danh sách (nhanh hơn, không có độ trễ
    // mạng, không cần người dùng tự load lại trang).
    ref.listen(_expenseChangeEventProvider(widget.group.id), (previous, next) {
      if (next == null) return;
      setState(() {
        final index = _items.indexWhere((e) => e.id == next.summary.id);
        if (index != -1) {
          _items[index] = next.summary;
        } else {
          _items.insert(0, next.summary);
          _totalCount += 1;
          ref.read(_expenseTotalProvider(widget.group.id).notifier).state = _totalCount;
        }
      });
      // Tiêu thụ xong thì dọn lại null, để không chèn trùng nếu tab này build
      // lại vì lý do khác (VD xoay màn hình) trước khi có thay đổi mới.
      ref.read(_expenseChangeEventProvider(widget.group.id).notifier).state = null;
    });

    final chips = _activeChips;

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
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Tổng cộng ($_totalCount)', style: TextStyle(color: colorScheme.onSurfaceVariant)),
              MoneyText(_totalAmount, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildList() {
    if (_isLoadingFirstPage) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [for (var i = 0; i < 4; i++) const SkeletonListTile(trailingWidth: 60)],
      );
    }
    if (_firstPageError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(AppFailure.fromDio(_firstPageError!).message ?? 'Không tải được danh sách khoản chi'),
            const SizedBox(height: 8),
            TextButton(onPressed: _search, child: const Text('Thử lại')),
          ],
        ),
      );
    }
    if (_items.isEmpty) {
      return EmptyStateView(
        message: _filter.isEmpty ? 'Nhóm chưa có khoản chi nào' : 'Không tìm thấy khoản chi nào khớp',
        icon: _filter.isEmpty ? Icons.inbox_outlined : Icons.search_off_rounded,
      );
    }

    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    final myMemberId =
        widget.group.members.where((m) => m.userId == myUserId).map((m) => m.id).firstOrNullSafe();

    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        for (final item in _items)
          _ExpenseRow(
            group: widget.group,
            item: item,
            myMemberId: myMemberId,
            myUserId: myUserId,
            onEdited: (updated) => setState(() {
              final index = _items.indexWhere((e) => e.id == updated.id);
              if (index != -1) _items[index] = updated;
            }),
          ),
        if (_isLoadingMore)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
      ],
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? firstOrNullSafe() => isEmpty ? null : first;
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({
    required this.group,
    required this.item,
    required this.myMemberId,
    required this.myUserId,
    required this.onEdited,
  });

  final GroupDetail group;
  final ExpenseSummary item;
  final String? myMemberId;
  final String? myUserId;

  /// Gọi lại khi màn sửa đóng lại và có thay đổi thật, kèm khoản chi sau khi
  /// sửa — để tab cập nhật thẳng dòng này, không cần gọi lại API danh sách.
  final ValueChanged<ExpenseSummary> onEdited;

  String _memberName(String memberId) {
    final matches = group.members.where((m) => m.id == memberId);
    return matches.isEmpty ? 'Một thành viên' : matches.first.displayName;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final myShareEntry = item.shares.where((s) => s.groupMemberId == myMemberId);
    final myShare = myShareEntry.isEmpty ? null : myShareEntry.first.amount;
    final myNet = myMemberId == null
        ? null
        : myNetForExpense(amIPayer: item.paidByMemberId == myMemberId, amount: item.amount, myShare: myShare);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.receipt_long_rounded, color: colorScheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    _StatusChip(status: item.status),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Đã trả bởi ${_memberName(item.paidByMemberId)} · ${formatActivityTime(item.spentAt)}',
                  style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                ),
                Text(
                  'Chia ${item.shares.length} người',
                  style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                children: [
                  // Tổng khoản chi: trung tính, không dấu — để tách khỏi phần ròng của bạn bên dưới.
                  Text(
                    formatVndCompact(item.amount),
                    style: TextStyle(fontWeight: FontWeight.bold, color: colorScheme.onSurface),
                  ),
                  // QT-06: chỉ người tạo mới sửa được — ẩn hẳn ở client thay vì
                  // để người khác bấm rồi mới nhận lỗi 403 từ server.
                  if (myUserId != null && item.createdByUserId == myUserId)
                    IconButton(
                      tooltip: 'Sửa khoản chi',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () => context
                          .push('${AppRoute.createExpense}?groupId=${group.id}&expenseId=${item.id}')
                          .then((result) {
                            if (result is ExpenseChangeResult) onEdited(result.summary);
                          }),
                    ),
                ],
              ),
              if (myNet != null)
                Text(
                  '${formatVndCompactSigned(myNet.amount)} · ${myNet.label}',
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
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isLocked = status == 'LOCKED';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isLocked ? colorScheme.surfaceContainerHighest : colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLocked) ...[
            Icon(Icons.lock_outline_rounded, size: 10, color: colorScheme.onSurfaceVariant),
            const SizedBox(width: 3),
          ],
          Text(
            isLocked ? 'Đã khóa' : 'Đang mở',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: isLocked ? colorScheme.onSurfaceVariant : colorScheme.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}
