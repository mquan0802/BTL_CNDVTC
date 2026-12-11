import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/ledger_cache.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/shimmer.dart';
import '../data/groups_service.dart';
import '../data/ledger_service.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Tải trang mới nhất và ghi đè bản lưu; màn hình luôn đọc bản lưu.
final _ledgerFetchProvider = FutureProvider.autoDispose.family<void, String>((ref, groupId) async {
  ref.refetchOnReconnect();
  final page = await ref.watch(ledgerServiceProvider).getLedger(groupId);
  await saveLedger(ref.read(localStoreProvider), groupId, page);
});

final _cachedLedgerProvider = StreamProvider.autoDispose.family<CachedLedger?, String>(
  (ref, groupId) => ref.watch(groupsRepositoryProvider).watchLedger(groupId),
);

class _OlderLedger {
  const _OlderLedger({this.items = const [], this.fetched = 0, this.total, this.loading = false});

  final List<LedgerEntry> items;

  /// Số dòng máy chủ đã trả qua các trang cũ — cộng với trang đầu ra `offset` của trang kế.
  final int fetched;

  /// `total` của lần tải gần nhất (mới hơn bản trong trang đầu đã lưu).
  final int? total;
  final bool loading;
}

/// Các trang cũ hơn trang đầu: gọi thẳng máy chủ, chỉ giữ trong RAM, KHÔNG lưu kho — dung lượng trên
/// máy cố định ở trang đầu. Rời màn là bỏ, mở lại bắt đầu từ trang đầu.
// ponytail: phân trang theo offset — có sự kiện mới chen lên đầu thì trang kế lặp lại vài dòng
// (đã lọc trùng theo id), không sót dòng nào vì nhật ký chỉ ghi thêm. Đổi sang cursor nếu thấy chậm.
class _OlderLedgerNotifier extends Notifier<_OlderLedger> {
  _OlderLedgerNotifier(this.groupId);

  final String groupId;

  @override
  _OlderLedger build() => const _OlderLedger();

  Future<void> loadMore(int offset) async {
    final before = state;
    if (before.loading) return;
    state = _OlderLedger(items: before.items, fetched: before.fetched, total: before.total, loading: true);
    try {
      final page = await ref.read(ledgerServiceProvider).getLedger(groupId, offset: offset);
      if (!ref.mounted) return;
      state = _OlderLedger(
        items: [...before.items, ...page.items],
        fetched: before.fetched + page.items.length,
        total: page.total,
      );
    } catch (_) {
      if (ref.mounted) state = before;
      rethrow;
    }
  }
}

final _olderLedgerProvider =
    NotifierProvider.autoDispose.family<_OlderLedgerNotifier, _OlderLedger, String>(_OlderLedgerNotifier.new);

/// Mô tả cách hiển thị một loại sự kiện nhật ký: icon, màu và cách dựng
/// tiêu đề/mô tả từ actor (người thực hiện) + target (đối tượng bị tác động,
/// khi khác actor — VD người được thêm/xóa khỏi nhóm, chủ nhóm mới).
class _EventPresentation {
  const _EventPresentation({required this.icon, required this.colorOf, required this.build});

  final IconData icon;
  final Color Function(ColorScheme scheme) colorOf;
  final ({String title, String description}) Function(LedgerEntry entry, String actorName, String? targetName)
  build;
}

/// '"Cafe" · 5.000 đ' từ dữ liệu khoản chi kèm bản ghi (sau khi tạo/sửa, trước khi xóa);
/// bản ghi cũ thiếu dữ liệu thì về câu chung 'một khoản chi'.
String _expenseLabel(LedgerEntry entry, {bool withAmount = false}) {
  final data = entry.afterData ?? entry.beforeData;
  final title = data?['title'] as String?;
  if (title == null || title.isEmpty) return 'một khoản chi';
  final amount = data?['amount'] as String?;
  return withAmount && amount != null ? '"$title" · ${formatVndForDisplay(amount)}' : '"$title"';
}

final Map<String, _EventPresentation> _presentations = {
  'GROUP_CREATED': _EventPresentation(
    icon: Icons.flag_rounded,
    colorOf: (s) => s.primary,
    build: (entry, actor, extra) {
      final name = entry.afterData?['name'] as String?;
      return (title: 'Tạo nhóm', description: name != null ? '$actor đã tạo nhóm "$name"' : '$actor đã tạo nhóm');
    },
  ),
  // "actor" là người GỌI API (trưởng nhóm thêm/xóa, hoặc chính người tự vào/rời
  // bằng QR) — khác với "target", người THỰC SỰ được thêm/xóa (lấy từ afterData.userId).
  // Hai người trùng nhau khi tự vào/tự rời, khác nhau khi trưởng nhóm thao tác hộ.
  'MEMBER_ADDED': _EventPresentation(
    icon: Icons.person_add_alt_1_rounded,
    colorOf: (s) => s.tertiary,
    build: (entry, actor, target) {
      final name = target ?? 'Một thành viên';
      final isSelf = entry.actorUserId == (entry.afterData?['userId'] as String?);
      return (
        title: 'Thành viên mới tham gia',
        description: isSelf ? '$name đã tham gia nhóm' : '$actor đã thêm $name vào nhóm',
      );
    },
  ),
  'MEMBER_REMOVED': _EventPresentation(
    icon: Icons.person_remove_alt_1_rounded,
    colorOf: (s) => s.error,
    build: (entry, actor, target) {
      final name = target ?? 'Một thành viên';
      final isSelf = entry.actorUserId == (entry.afterData?['userId'] as String?);
      return (
        title: 'Thành viên rời nhóm',
        description: isSelf ? '$name đã rời khỏi nhóm' : '$actor đã xóa $name khỏi nhóm',
      );
    },
  ),
  'OWNERSHIP_TRANSFERRED': _EventPresentation(
    icon: Icons.swap_horiz_rounded,
    colorOf: (s) => s.secondary,
    build: (entry, actor, target) => (
      title: 'Chuyển quyền trưởng nhóm',
      description: target != null ? '$actor đã chuyển quyền trưởng nhóm cho $target' : '$actor đã chuyển quyền trưởng nhóm',
    ),
  ),
  'GROUP_ARCHIVED': _EventPresentation(
    icon: Icons.archive_rounded,
    colorOf: (s) => s.onSurfaceVariant,
    build: (entry, actor, extra) => (title: 'Lưu trữ nhóm', description: '$actor đã lưu trữ nhóm'),
  ),
  'GROUP_UNARCHIVED': _EventPresentation(
    icon: Icons.unarchive_rounded,
    colorOf: (s) => s.primary,
    build: (entry, actor, extra) => (title: 'Bỏ lưu trữ nhóm', description: '$actor đã bỏ lưu trữ nhóm'),
  ),
  'EXPENSE_CREATED': _EventPresentation(
    icon: Icons.receipt_long_rounded,
    colorOf: (s) => s.primary,
    build: (entry, actor, extra) => (title: 'Tạo khoản chi', description: '$actor đã thêm ${_expenseLabel(entry, withAmount: true)}'),
  ),
  'EXPENSE_UPDATED': _EventPresentation(
    icon: Icons.edit_rounded,
    colorOf: (s) => s.secondary,
    build: (entry, actor, extra) => (title: 'Sửa khoản chi', description: '$actor đã sửa ${_expenseLabel(entry)}'),
  ),
  'EXPENSE_DELETED': _EventPresentation(
    icon: Icons.delete_rounded,
    colorOf: (s) => s.error,
    build: (entry, actor, extra) => (title: 'Xóa khoản chi', description: '$actor đã xóa ${_expenseLabel(entry)}'),
  ),
  'EXPENSE_APPROVED': _EventPresentation(
    icon: Icons.thumb_up_alt_outlined,
    colorOf: (s) => s.primary,
    build: (entry, actor, extra) =>
        (title: 'Đồng thuận khoản chi', description: '$actor đã đồng thuận ${_expenseLabel(entry)}'),
  ),
  'EXPENSE_REJECTED': _EventPresentation(
    icon: Icons.thumb_down_alt_outlined,
    colorOf: (s) => s.error,
    build: (entry, actor, extra) =>
        (title: 'Không đồng thuận khoản chi', description: '$actor không đồng thuận ${_expenseLabel(entry)}'),
  ),
  // Một thay đổi ngoại tuyến bị loại theo quy tắc xung đột hoặc do người sửa chọn giữ bản máy chủ (spec G3-8).
  'EXPENSE_OFFLINE_CHANGE_DISCARDED': _EventPresentation(
    icon: Icons.sync_problem_rounded,
    colorOf: (s) => s.error,
    build: (entry, actor, extra) => (
      title: 'Thay đổi ngoại tuyến không được áp dụng',
      description: '$actor — ${switch (entry.afterData?['reason']) {
        'SUPERSEDED' => 'đã có bản mới hơn',
        'DELETED_ON_SERVER' => 'khoản chi đã bị xóa',
        'USER_KEPT_SERVER' => 'người sửa chọn giữ bản trên máy chủ',
        _ => 'không rõ lý do',
      }}',
    ),
  ),
  'SETTLEMENT_CREATED': _EventPresentation(
    icon: Icons.payments_rounded,
    colorOf: (s) => s.tertiary,
    build: (entry, actor, extra) => (title: 'Ghi nhận thanh toán', description: '$actor đã ghi nhận một thanh toán'),
  ),
  'SETTLEMENT_CONFIRMED': _EventPresentation(
    icon: Icons.check_circle_rounded,
    colorOf: (s) => s.primary,
    build: (entry, actor, extra) => (title: 'Xác nhận thanh toán', description: '$actor đã xác nhận một thanh toán'),
  ),
};

const _fallbackPresentation = _EventPresentation(
  icon: Icons.event_note_rounded,
  colorOf: _fallbackColor,
  build: _fallbackBuild,
);

Color _fallbackColor(ColorScheme s) => s.onSurfaceVariant;

({String title, String description}) _fallbackBuild(LedgerEntry entry, String actor, String? extra) {
  return (title: entry.action, description: '$actor đã thực hiện một thay đổi');
}

class LedgerTab extends ConsumerWidget {
  const LedgerTab({required this.group, super.key});

  final GroupDetail group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fetch = ref.watch(_ledgerFetchProvider(group.id));
    final cached = ref.watch(_cachedLedgerProvider(group.id)).value;

    if (cached != null) {
      if (cached.page.items.isEmpty) return const EmptyStateView();
      final older = ref.watch(_olderLedgerProvider(group.id));
      final seen = <String>{};
      final items = [
        for (final e in [...cached.page.items, ...older.items])
          if (seen.add(e.id)) e,
      ];
      final total = older.total ?? cached.page.total;
      final nextOffset = cached.page.items.length + older.fetched;
      final offline = fetch.hasError;

      Widget? footer;
      if (nextOffset < total) {
        footer = Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Center(
            child: offline
                ? Text(
                    'Kết nối mạng để xem các sự kiện cũ hơn',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  )
                : older.loading
                ? const CircularProgressIndicator()
                : OutlinedButton(
                    onPressed: () async {
                      try {
                        await ref.read(_olderLedgerProvider(group.id).notifier).loadMore(nextOffset);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(userMessage(e))));
                        }
                      }
                    },
                    child: const Text('Tải thêm'),
                  ),
          ),
        );
      }
      // Lượt tải mới lỗi (thường là mất mạng) → đang xem bản lưu, nói rõ mốc của nó.
      return _LedgerList(
        group: group,
        items: items,
        total: total,
        staleAt: offline ? cached.fetchedAt : null,
        footer: footer,
      );
    }
    if (fetch.hasError) {
      // Máy mất mạng thật: chưa có gì để tải. Máy chủ chết (máy vẫn có mạng) hoặc lỗi
      // khác: AppErrorView đã tự ra đúng câu "Không thể kết nối máy chủ" kèm nút thử lại.
      return ref.watch(connectivityStateProvider) == ConnectivityState.deviceOffline
          ? const EmptyStateView(
              message: 'Chưa có nhật ký ngoại tuyến cho nhóm này. Cần kết nối mạng một lần để tải.',
              icon: Icons.cloud_off_rounded,
            )
          : AppErrorView(failure: fetch.error!, onRetry: () => ref.invalidate(_ledgerFetchProvider(group.id)));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [for (var i = 0; i < 5; i++) const SkeletonListTile()],
    );
  }
}

class _LedgerList extends StatelessWidget {
  const _LedgerList({required this.group, required this.items, required this.total, this.staleAt, this.footer});

  final GroupDetail group;
  final List<LedgerEntry> items;
  final int total;

  /// Nút "Tải thêm" / vòng tải / lời nhắc cần mạng; null khi đã hết sự kiện.
  final Widget? footer;

  /// Khác null khi lượt tải mới lỗi: hiện mốc của bản đang xem (đã lưu từ trước).
  final DateTime? staleAt;

  String _actorName(String userId) {
    for (final member in group.members) {
      if (member.userId == userId) return member.displayName;
    }
    return 'Một thành viên';
  }

  /// Tên của "đối tượng bị tác động" (khác actor) cho từng loại sự kiện —
  /// người được thêm/xóa khỏi nhóm, hoặc chủ nhóm mới. Trả về null nếu sự
  /// kiện không có target riêng biệt (actor tự mô tả đủ, VD GROUP_ARCHIVED).
  String? _targetName(LedgerEntry entry) {
    switch (entry.action) {
      case 'MEMBER_ADDED':
      case 'MEMBER_REMOVED':
        final userId = entry.afterData?['userId'] as String?;
        return userId == null ? null : _actorName(userId);
      case 'OWNERSHIP_TRANSFERRED':
        final userId = entry.afterData?['ownerUserId'] as String?;
        return userId == null ? null : _actorName(userId);
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Flexible: chữ phóng to thì tiêu đề tự cắt, số sự kiện bên phải vẫn hiện đủ.
            Flexible(
              child: Text(
                'DÒNG THỜI GIAN HOẠT ĐỘNG',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: colorScheme.onSurfaceVariant),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(20)),
              child: Text(
                '$total sự kiện',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (staleAt != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Nhật ký cập nhật lúc ${formatDateTimeForDisplay(staleAt!.toLocal())}',
              style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
            ),
          ),
        for (var i = 0; i < items.length; i++)
          _LedgerRow(
            entry: items[i],
            actorName: _actorName(items[i].actorUserId),
            targetName: _targetName(items[i]),
            isLast: i == items.length - 1,
          ),
        if (footer != null) footer!,
      ],
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.entry, required this.actorName, required this.targetName, required this.isLast});

  final LedgerEntry entry;
  final String actorName;
  final String? targetName;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final presentation = _presentations[entry.action] ?? _fallbackPresentation;
    final dotColor = presentation.colorOf(colorScheme);
    final content = presentation.build(entry, actorName, targetName);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 20,
              child: Column(
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                  ),
                  if (!isLast) Expanded(child: Container(width: 2, color: colorScheme.outlineVariant)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: cardDecoration(colorScheme),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(content.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        Text(
                          formatActivityTime(entry.createdAt),
                          style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(content.description, style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
