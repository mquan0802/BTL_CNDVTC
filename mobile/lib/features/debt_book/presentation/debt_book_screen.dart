import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/tab_header.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../../../core/offline/queue/outbox_store.dart';
import '../../expenses/presentation/expense_detail_sheet.dart';
import '../../groups/presentation/group_detail_screen.dart' show SyncChip;
import '../../groups/presentation/queued_expense_sheet.dart';
import '../../sync/presentation/conflict_screen.dart';
import '../../sync/presentation/pending_change_sheet.dart';
import '../../friends/presentation/friend_debt_screen.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../../search/data/expense_search_service.dart';
import '../data/debt_book_queue.dart';
import '../data/debt_book_service.dart';
import 'pick_friends_sheet.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Tab "Sổ nợ" (spec 2026-11-19-ban-be-so-no-design.md, Mục 3.2): sổ khoản chi cá nhân ngoài nhóm — thẻ tổng
/// hai chiều và danh sách khoản chi (không gồm thanh toán — xem Lịch sử ở tab Bạn bè). Trả tiền qua màn "Nợ với X".
class DebtBookScreen extends ConsumerStatefulWidget {
  const DebtBookScreen({super.key});

  @override
  ConsumerState<DebtBookScreen> createState() => _DebtBookScreenState();
}

class _DebtBookScreenState extends ConsumerState<DebtBookScreen> {
  /// Các trang sau trang đầu; trang đầu nằm ở `debtBookExpensesProvider` — provider làm mới thì xóa phần nối thêm.
  final _more = <DebtBookExpense>[];
  DebtBookExpensePage? _seenFirst;
  DebtBookFilter _filter = const DebtBookFilter();
  String? _cursor;
  bool _loadingMore = false;
  Timer? _searchDebounce;

  /// Khoản tạo mới vừa rời hàng đợi (đã gửi xong) nhưng trang mới từ máy chủ chưa về: giữ tạm để dòng không nháy
  /// mất rồi hiện lại. Xóa khi trang đầu mới về.
  final _justSent = <String, DebtBookExpense>{};
  List<DebtBookExpense> _lastCreates = const [];

  /// Bấm một khoản: giống màn nhóm — khoản tạo chưa lên máy chủ → sheet khoản đang chờ; xung đột → màn xung đột;
  /// sửa/xóa đang chờ → sheet thay đổi đang chờ; còn lại → bảng chi tiết khoản.
  VoidCallback? _tapFor(DebtBookExpense item) {
    final op = item.op;
    if (op == null) return () => _openExpense(item);
    if (item.syncState == SyncState.synced) return null; // vừa gửi xong, đợi bản của máy chủ
    if (op.op == OutboxOp.createExpense && item.local != null && item.syncState != SyncState.conflict) {
      return () => showQueuedExpenseSheet(context, groupId: item.groupId, expense: item.local!);
    }
    if (item.syncState == SyncState.conflict) {
      return () =>
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ConflictScreen(localId: op.localId)));
    }
    return () => showPendingChangeSheet(context, op: op);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  /// Gõ tìm: đợi 300 ms sau phím cuối mới đổi bộ lọc (mỗi lần đổi là một lượt gọi máy chủ).
  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _filter = _filter.withQuery(value));
    });
  }

  Future<void> _openFilterSheet() async {
    final picked = await showModalBottomSheet<DebtBookFilter>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _FilterSheet(initial: _filter),
    );
    if (picked != null && mounted) setState(() => _filter = _filter.withConditions(picked));
  }

  Future<void> _record() async {
    final friendIds = await showPickFriendsSheet(context);
    if (friendIds == null || friendIds.isEmpty || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final groupId = await ref.read(debtBookServiceProvider).openHiddenGroup(friendIds);
      if (!mounted) return;
      await context.push('${AppRoute.createExpense}?groupId=$groupId');
      if (mounted) refreshDebtViews(ref);
    } catch (error) {
      messenger.showSnackBarNow(SnackBar(content: Text(userMessage(error))));
    }
  }

  Future<void> _loadMore() async {
    final cursor = _cursor;
    if (_loadingMore || cursor == null) return;
    setState(() => _loadingMore = true);
    try {
      final page = await ref.read(debtBookServiceProvider).listExpenses(cursor: cursor, filter: _filter);
      if (!mounted) return;
      setState(() {
        _more.addAll(page.items);
        _cursor = page.nextCursor;
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(userMessage(error))));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  /// Khoản chi: kéo nhóm ẩn của khoản về máy rồi mở bảng chi tiết khoản sẵn có (xem, sửa) — không vào màn nhóm.
  Future<void> _openExpense(DebtBookExpense item) async {
    final messenger = ScaffoldMessenger.of(context);
    // Đọc hết trước `await` — rời màn giữa chừng thì `ref` không còn dùng được.
    final groups = ref.read(groupsRepositoryProvider);
    final finance = ref.read(groupFinanceRepositoryProvider);
    await ref.read(groupSyncEngineProvider).refresh(item.groupId, force: true);
    final group = await groups.watchGroupDetail(item.groupId).first;
    final expenses = await finance.watchExpenses(item.groupId, const ExpenseSearchFilter()).first;
    final expense = expenses.items.where((e) => e.summary.id == item.id).firstOrNull;
    if (!mounted) return;
    if (group == null || expense == null) {
      messenger.showSnackBarNow(const SnackBar(content: Text('Không mở được khoản này. Vui lòng thử lại.')));
      return;
    }
    final myUserId = ref.read(userProfileNotifierProvider).value?.id;
    final myMemberId = group.members.where((m) => m.userId == myUserId).map((m) => m.id).firstOrNull;
    final canEdit =
        myUserId != null && expense.summary.createdByUserId == myUserId && expense.summary.status != 'LOCKED';
    await showExpenseDetailSheet(
      context,
      group: group,
      expense: expense,
      myMemberId: myMemberId,
      onEdit: canEdit
          ? () async {
              await context.push('${AppRoute.createExpense}?groupId=${group.id}&expenseId=${item.id}');
              if (mounted) refreshDebtViews(ref);
            }
          : null,
    );
    if (mounted) refreshDebtViews(ref);
  }

  Future<void> _openPeople(List<FriendDebt> owing) async {
    if (owing.isEmpty) return;
    final friendId = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final d in owing)
              ListTile(
                title: Text(d.displayName, overflow: TextOverflow.ellipsis),
                subtitle: Text(_debtLine(sheetContext, d).$1),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(sheetContext).pop(d.friendId),
              ),
          ],
        ),
      ),
    );
    if (friendId != null && mounted) await openFriendDebt(context, friendId);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final activity = ref.watch(debtBookExpensesProvider(_filter));
    final queue = ref.watch(debtBookQueueProvider).value ?? const DebtBookQueue();
    if (!identical(queue.creates, _lastCreates)) {
      final still = {for (final c in queue.creates) c.id};
      for (final c in _lastCreates) {
        if (!still.contains(c.id) && c.syncState != SyncState.dead) {
          _justSent[c.id] = c.withSync(SyncState.synced, op: c.op);
        }
      }
      _lastCreates = queue.creates;
    }

    return Scaffold(
      backgroundColor: pageColor(colorScheme),
      floatingActionButton: FloatingActionButton(
        heroTag: 'debt-book-fab',
        tooltip: 'Ghi khoản',
        shape: const CircleBorder(),
        onPressed: _record,
        child: const Icon(Icons.add_rounded, size: 30),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TabHeader.text('Chi riêng'),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  refreshDebtViews(ref);
                  await ref.read(debtBookExpensesProvider(_filter).future);
                },
                // Ô tìm và nút lọc nằm NGOÀI nhánh loading/data: đổi từ khóa là đổi khóa provider (về trạng thái đang
                // tải), nếu nằm trong nhánh data thì ô tìm bị gỡ khỏi cây và mất focus khi đang gõ.
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.extentAfter < 300) _loadMore();
                    return false;
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    children: [
                      _SummaryCard(onTapPeople: _openPeople),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          // Ô tìm dạng viên thuốc nền trắng, không viền — nổi lên nền trang bằng bóng nhẹ như các thẻ.
                          Expanded(
                            child: DecoratedBox(
                              decoration: cardDecoration(colorScheme, radius: 24),
                              child: TextField(
                                onChanged: _onSearchChanged,
                                textInputAction: TextInputAction.search,
                                decoration: InputDecoration(
                                  hintText: 'Tìm theo tên khoản chi',
                                  hintStyle: TextStyle(color: colorScheme.onSurfaceVariant),
                                  prefixIcon: Icon(Icons.search_rounded, color: colorScheme.onSurfaceVariant),
                                  isDense: true,
                                  filled: true,
                                  fillColor: cardColor(colorScheme),
                                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(24),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          // Nút lọc tròn nền trắng; đang lọc thì nền nhạt màu chủ đạo, icon màu chủ đạo.
                          DecoratedBox(
                            decoration: cardDecoration(colorScheme, radius: 24),
                            child: IconButton(
                              tooltip: 'Lọc',
                              isSelected: _filter.hasConditions,
                              onPressed: _openFilterSheet,
                              style: IconButton.styleFrom(
                                fixedSize: const Size(48, 48),
                                backgroundColor:
                                    _filter.hasConditions ? tintColor(colorScheme) : cardColor(colorScheme),
                                foregroundColor: colorScheme.onSurface,
                              ),
                              icon: const Icon(Icons.tune_rounded),
                              selectedIcon: Icon(Icons.tune_rounded, color: colorScheme.primary),
                            ),
                          ),
                        ],
                      ),
                      if (_filter.hasConditions)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Đang lọc: ${_conditionsLabel(_filter)}',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                              ),
                            ),
                            TextButton(
                              onPressed: () => setState(() => _filter = _filter.withConditions(const DebtBookFilter())),
                              child: const Text('Xóa lọc'),
                            ),
                          ],
                        ),
                      const SizedBox(height: 8),
                      // Tải lại ngầm (khoản vừa gửi xong, kéo làm mới) thì giữ danh sách cũ, không chớp vòng xoay.
                      ...activity.when<List<Widget>>(
                        skipLoadingOnReload: true,
                        loading: () => const [
                          Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
                        ],
                        error: (error, _) => [
                          Padding(
                            padding: const EdgeInsets.only(top: 24),
                            child: Column(
                              children: [
                                Text(userMessage(error), textAlign: TextAlign.center),
                                TextButton(
                                  onPressed: () => ref.invalidate(debtBookExpensesProvider(_filter)),
                                  child: const Text('Thử lại'),
                                ),
                              ],
                            ),
                          ),
                        ],
                        data: (first) {
                          if (!identical(first, _seenFirst)) {
                            _seenFirst = first;
                            _more.clear();
                            _cursor = first.nextCursor;
                            _justSent.clear();
                          }
                          final serverIds = {
                            for (final e in [...first.items, ..._more]) e.id
                          };
                          final items = [
                            ...queue.creates.where(_filter.matches),
                            ..._justSent.values.where((e) => !serverIds.contains(e.id) && _filter.matches(e)),
                            for (final e in [...first.items, ..._more]) queue.apply(e),
                          ];
                          return [
                            if (items.isEmpty && _filter.isEmpty) const _EmptyHint(),
                            if (items.isEmpty && !_filter.isEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 32),
                                child: Text(
                                  'Không có khoản nào khớp',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                                ),
                              ),
                            for (final item in items) _ExpenseTile(item: item, onTap: _tapFor(item)),
                            if (_loadingMore)
                              const Padding(
                                padding: EdgeInsets.all(16),
                                child: Center(child: CircularProgressIndicator()),
                              ),
                          ];
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

(String, Color) _debtLine(BuildContext context, FriendDebt d) {
  final scheme = Theme.of(context).colorScheme;
  final amount = formatVndForDisplay(BigInt.parse(d.netAmount).abs().toString());
  return switch (d.sign) {
    1 => ('${d.displayName} nợ bạn $amount', scheme.primary),
    -1 => ('Bạn nợ ${d.displayName} $amount', scheme.error),
    _ => ('Đã cân bằng', scheme.onSurfaceVariant),
  };
}

/// Hai thẻ "Bạn được nợ" / "Bạn đang nợ" — chỉ phần ngoài nhóm. Bấm một thẻ → chọn người theo đúng chiều đó → màn
/// "Nợ với X".
class _SummaryCard extends ConsumerWidget {
  const _SummaryCard({required this.onTapPeople});

  final void Function(List<FriendDebt> people) onTapPeople;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final debts = ref.watch(friendDebtsProvider).value ?? const <FriendDebt>[];
    final owesMe = debts.where((d) => d.sign > 0).toList();
    final iOwe = debts.where((d) => d.sign < 0).toList();
    BigInt sum(List<FriendDebt> list) => list.fold(BigInt.zero, (t, d) => t + BigInt.parse(d.netAmount).abs());

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _DebtFigureCard(
              label: 'Bạn được nợ',
              amount: sum(owesMe),
              color: scheme.primary,
              caption: owesMe.isEmpty ? 'Không ai nợ bạn' : '${owesMe.length} người nợ bạn',
              onTap: () => onTapPeople(owesMe),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _DebtFigureCard(
              label: 'Bạn đang nợ',
              amount: sum(iOwe),
              color: scheme.error,
              caption: iOwe.isEmpty ? 'Bạn đã sòng phẳng' : 'Bạn nợ ${iOwe.length} người',
              onTap: () => onTapPeople(iOwe),
            ),
          ),
        ],
      ),
    );
  }
}

class _DebtFigureCard extends StatelessWidget {
  const _DebtFigureCard({
    required this.label,
    required this.amount,
    required this.color,
    required this.caption,
    required this.onTap,
  });

  final String label;
  final BigInt amount;
  final Color color;
  final String caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: cardDecoration(scheme),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.onSurface),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatVndForDisplay(amount.toString()),
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Thẻ một khoản: ô icon + tên + số tiền; những người cùng khoản; kẻ ngăn; ai trả (phần của mình) + ngày chi.
/// Người khác trả thì dòng "ai trả" tô màu nợ — đó là phần mình đang nợ.
class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({required this.item, this.onTap});

  final DebtBookExpense item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 13, color: scheme.onSurfaceVariant);
    final payer = item.paidByMe ? 'Bạn trả' : '${item.payerName} trả · phần bạn ${formatVndForDisplay(item.myShare)}';
    final state = item.syncState;
    final struck = state == SyncState.dead || state == SyncState.pendingDelete;
    final showChip = state != SyncState.synced;
    // Màu ô icon cố định theo tên khoản (không theo vị trí — thêm khoản mới không làm đổi màu các khoản cũ).
    final (iconBg, iconFg) = avatarColors(item.title.codeUnits.fold(0, (a, b) => a + b));

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: cardDecoration(scheme),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
                        child: Icon(Icons.description_outlined, size: 22, color: iconFg),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.title,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      decoration: struck ? TextDecoration.lineThrough : null,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  formatVndForDisplay(item.amount),
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                            if (item.otherMemberNames.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(Icons.people_alt_outlined, size: 15, color: scheme.onSurfaceVariant),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      'Với ${item.otherMemberNames.join(', ')}',
                                      overflow: TextOverflow.ellipsis,
                                      style: muted,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (showChip)
                              ...[const SizedBox(height: 6), SyncChip(state: state)]
                            else if (item.status == 'PENDING_APPROVAL' || item.status == 'REJECTED') ...[
                              const SizedBox(height: 6),
                              Text(
                                item.status == 'REJECTED' ? 'Bị từ chối' : 'Chờ đồng thuận',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: item.status == 'REJECTED' ? scheme.error : scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.5)),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          payer,
                          overflow: TextOverflow.ellipsis,
                          style: item.paidByMe
                              ? TextStyle(fontSize: 13, color: scheme.onSurface)
                              : TextStyle(fontSize: 13, color: scheme.error),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(formatDateForDisplay(item.spentAt), style: muted),
                    ],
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

String _payerLabel(DebtBookPayer p) => switch (p) {
      DebtBookPayer.all => 'Tất cả',
      DebtBookPayer.me => 'Bạn trả',
      DebtBookPayer.others => 'Bạn bè trả',
    };

/// "Bạn trả · Tháng này" — mô tả các điều kiện đang lọc.
String _conditionsLabel(DebtBookFilter f) => [
      if (f.payer != DebtBookPayer.all) _payerLabel(f.payer),
      if (f.periodLabel != null) f.periodLabel!,
    ].join(' · ');

/// Bảng lọc: Ai trả + Thời gian. Chọn xong bấm "Áp dụng" mới đổi danh sách; "Đặt lại" đưa về mặc định trong bảng.
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});

  final DebtBookFilter initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late DebtBookFilter _draft = widget.initial;

  void _setPeriod(String label) {
    final now = DateTime.now();
    final thisMonth = DateTime(now.year, now.month);
    setState(() {
      _draft = switch (label) {
        'Tháng này' => _withPeriod(thisMonth, DateTime(now.year, now.month + 1), label),
        'Tháng trước' => _withPeriod(DateTime(now.year, now.month - 1), thisMonth, label),
        _ => _withPeriod(null, null, null),
      };
    });
  }

  DebtBookFilter _withPeriod(DateTime? from, DateTime? to, String? label) =>
      DebtBookFilter(payer: _draft.payer, from: from, to: to, periodLabel: label);

  Future<void> _pickCustom() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _draft.from == null || _draft.to == null
          ? null
          : DateTimeRange(start: _draft.from!, end: _draft.to!.subtract(const Duration(days: 1))),
    );
    if (range == null || !mounted) return;
    String dm(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
    setState(() => _draft = _withPeriod(
          DateTime(range.start.year, range.start.month, range.start.day),
          DateTime(range.end.year, range.end.month, range.end.day + 1),
          '${dm(range.start)} – ${dm(range.end)}',
        ));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    const presets = ['Tất cả', 'Tháng này', 'Tháng trước'];
    final period = _draft.periodLabel ?? 'Tất cả';
    final custom = _draft.periodLabel != null && !presets.contains(_draft.periodLabel);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ai trả', style: textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in DebtBookPayer.values)
                  ChoiceChip(
                    label: Text(_payerLabel(p)),
                    selected: _draft.payer == p,
                    onSelected: (_) => setState(
                      () => _draft =
                          DebtBookFilter(payer: p, from: _draft.from, to: _draft.to, periodLabel: _draft.periodLabel),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Thời gian', style: textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final label in presets)
                  ChoiceChip(label: Text(label), selected: period == label, onSelected: (_) => _setPeriod(label)),
                ChoiceChip(
                  label: Text(custom ? _draft.periodLabel! : 'Tự chọn…'),
                  selected: custom,
                  onSelected: (_) => _pickCustom(),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _draft = const DebtBookFilter()),
                    child: const Text('Đặt lại'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(_draft),
                    child: const Text('Áp dụng'),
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

class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 48, 16, 0),
        child: Text(
          'Chưa ghi khoản nào ngoài nhóm.\nBấm nút + để ghi cho mượn hoặc chia tiền với bạn bè.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
}
