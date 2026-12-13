import '../../../features/search/data/expense_search_service.dart';
import '../../money/money.dart';
import 'sync_models.dart';

const _foldGroups = {
  'a': 'àáạảãâầấậẩẫăằắặẳẵ',
  'e': 'èéẹẻẽêềếệểễ',
  'i': 'ìíịỉĩ',
  'o': 'òóọỏõôồốộổỗơờớợởỡ',
  'u': 'ùúụủũưừứựửữ',
  'y': 'ỳýỵỷỹ',
  'd': 'đ',
};

final _foldMap = {
  for (final group in _foldGroups.entries)
    for (final ch in group.value.split('')) ch: group.key,
};

/// Bỏ dấu tiếng Việt, đ → d, chữ thường — tương đương `unaccent(...) ILIKE` ở backend.
// ponytail: chỉ xử lý ký tự dựng sẵn (NFC); chuỗi tổ hợp NFD sẽ không khớp, thêm bước chuẩn hóa nếu gặp.
String foldVietnamese(String input) => input.toLowerCase().split('').map((c) => _foldMap[c] ?? c).join();

/// Cùng ngữ nghĩa với `ExpenseSearchService` ở backend: AND giữa các điều kiện,
/// OR trong một danh sách, luôn loại DELETED.
List<CachedExpense> applyExpenseFilter(Iterable<CachedExpense> items, ExpenseSearchFilter filter) {
  final rawQ = filter.q?.trim();
  final q = rawQ == null || rawQ.isEmpty ? null : foldVietnamese(rawQ);
  final statuses = filter.statuses;
  // "Đến ngày" là cả ngày đó: loại từ 00:00 ngày kế tiếp trở đi.
  final toExclusive = filter.toExclusive;

  final result = items.where((e) {
    final s = e.summary;
    if (s.status == 'DELETED') return false;
    if (statuses != null && statuses.isNotEmpty && !statuses.contains(s.status)) return false;
    if (filter.from != null && s.spentAt.isBefore(filter.from!)) return false;
    if (toExclusive != null && !s.spentAt.isBefore(toExclusive)) return false;
    if (filter.paidByMemberIds.isNotEmpty && !filter.paidByMemberIds.contains(s.paidByMemberId)) return false;
    if (filter.sharedByMemberIds.isNotEmpty &&
        !s.shares.any((share) => filter.sharedByMemberIds.contains(share.groupMemberId))) {
      return false;
    }
    if (q != null && !foldVietnamese(s.title).contains(q) && !foldVietnamese(e.description ?? '').contains(q)) {
      return false;
    }
    return true;
  }).toList()
    ..sort((a, b) {
      final byTime = b.summary.spentAt.compareTo(a.summary.spentAt);
      return byTime != 0 ? byTime : b.summary.id.compareTo(a.summary.id);
    });
  return result;
}

/// Tổng tiền các khoản tính vào số liệu: bỏ khoản lỗi/chờ xoá và khoản chưa đủ đồng thuận (khớp `getTotalSpent`).
String sumAmounts(Iterable<CachedExpense> items) => formatMoney(
      items
          .where((e) => e.counts && const {'ACTIVE', 'LOCKED'}.contains(e.summary.status))
          .fold(BigInt.zero, (total, e) => total + parseMoney(e.summary.amount)),
    );
