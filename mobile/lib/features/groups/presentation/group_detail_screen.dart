import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/shimmer.dart';
import '../../expenses/data/expenses_service.dart';
import '../../expenses/domain/debt_label.dart';
import '../../profile/presentation/user_profile_notifier.dart';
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
const _fakeTotalAmount = '4850000';
const _fakeLatestExpenseTime = 'Hôm qua, 19:30';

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
      floatingActionButton: FloatingActionButton(
        // heroTag: null — tắt Hero mặc định. FAB dùng chung 1 hero tag ngầm
        // định cho MỌI FloatingActionButton trong app; khi go_router build
        // lại các route trong ShellRoute (thay vì Navigator.push/pop kinh
        // điển), "chuyến bay" Hero đó có thể không khớp lại đúng nơi, khiến
        // FAB bị kẹt lại hiện đè lên cả các trang không liên quan (Trang chủ,
        // Nhóm, Hoạt động, Profile) sau khi rời màn chi tiết nhóm.
        heroTag: null,
        onPressed: () => context.push('${AppRoute.createExpense}?groupId=$groupId').then((result) {
          if (result is ExpenseChangeResult) {
            ref.read(_expenseChangeEventProvider(groupId).notifier).state = result;
          }
        }),
        child: const Icon(Icons.add_rounded),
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

    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              children: [
                _SummaryCard(colorScheme: colorScheme, memberCount: group.members.length),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => context.push('${AppRoute.createExpense}?groupId=${group.id}').then((result) {
                          if (result is ExpenseChangeResult) {
                            ref.read(_expenseChangeEventProvider(group.id).notifier).state = result;
                          }
                        }),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Thêm khoản chi'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _comingSoon(context),
                        icon: const Icon(Icons.swap_horiz_rounded),
                        label: const Text('Giải quyết nợ'),
                      ),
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
                _TransactionsTab(group: group, onFilterTap: () => _comingSoon(context)),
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
  const _SummaryCard({required this.colorScheme, required this.memberCount});

  final ColorScheme colorScheme;
  final int memberCount;

  @override
  Widget build(BuildContext context) {
    final perPerson = BigInt.parse(_fakeTotalAmount) ~/ BigInt.from(memberCount == 0 ? 1 : memberCount);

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
            formatVndForDisplay(_fakeTotalAmount),
            style: TextStyle(color: colorScheme.onPrimary, fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.schedule_rounded, size: 14, color: colorScheme.onPrimary.withValues(alpha: 0.85)),
                  const SizedBox(width: 4),
                  Text(
                    'Gần nhất: $_fakeLatestExpenseTime',
                    style: TextStyle(color: colorScheme.onPrimary.withValues(alpha: 0.85), fontSize: 12),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colorScheme.onPrimary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '~${formatVndForDisplay(perPerson.toString())}/người',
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
  const _TransactionsTab({required this.group, required this.onFilterTap});

  final GroupDetail group;
  final VoidCallback onFilterTap;

  @override
  ConsumerState<_TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends ConsumerState<_TransactionsTab> {
  final _scrollController = ScrollController();
  final List<ExpenseSummary> _items = [];

  String? _nextCursor;
  bool _isLoadingFirstPage = true;
  bool _isLoadingMore = false;
  Object? _firstPageError;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_maybeLoadMore);
    _loadFirstPage();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadFirstPage() async {
    setState(() {
      _isLoadingFirstPage = true;
      _firstPageError = null;
    });
    try {
      final page = await ref.read(expensesServiceProvider).listExpenses(widget.group.id);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _nextCursor = page.nextCursor;
      });
      ref.read(_expenseTotalProvider(widget.group.id).notifier).state = page.total;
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
      final page = await ref.read(expensesServiceProvider).listExpenses(widget.group.id, cursor: _nextCursor);
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _nextCursor = page.nextCursor;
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
          final total = ref.read(_expenseTotalProvider(widget.group.id));
          if (total != null) {
            ref.read(_expenseTotalProvider(widget.group.id).notifier).state = total + 1;
          }
        }
      });
      // Tiêu thụ xong thì dọn lại null, để không chèn trùng nếu tab này build
      // lại vì lý do khác (VD xoay màn hình) trước khi có thay đổi mới.
      ref.read(_expenseChangeEventProvider(widget.group.id).notifier).state = null;
    });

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
            TextButton(onPressed: _loadFirstPage, child: const Text('Thử lại')),
          ],
        ),
      );
    }

    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    final myMemberId =
        widget.group.members.where((m) => m.userId == myUserId).map((m) => m.id).firstOrNullSafe();

    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'GẦN ĐÂY',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: colorScheme.onSurfaceVariant),
            ),
            TextButton.icon(
              onPressed: widget.onFilterTap,
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: const Text('Lọc & Tìm'),
            ),
          ],
        ),
        if (_items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text('Chưa có khoản chi nào trong nhóm', style: TextStyle(color: colorScheme.onSurfaceVariant)),
          )
        else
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
    final debtLabel = myMemberId == null
        ? null
        : debtLabelForMe(amIPayer: item.paidByMemberId == myMemberId, amount: item.amount, myShare: myShare);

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
                  MoneyText('-${item.amount}', style: const TextStyle(fontWeight: FontWeight.bold)),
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
              if (debtLabel != null)
                Text(debtLabel, style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant)),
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
