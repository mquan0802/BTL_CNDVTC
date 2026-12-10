import '../../../features/expenses/data/expenses_service.dart';
import '../../../features/groups/data/groups_service.dart';
import '../../money/money.dart';
import 'expense_filter.dart';
import 'sync_models.dart';

/// Số dư từng thành viên theo Mục 6.1, từ dữ liệu trong kho.
Map<String, String> computeGroupBalances(Iterable<CachedExpense> expenses, Iterable<CachedSettlement> settlements) {
  final paid = <String, BigInt>{};
  final owed = <String, BigInt>{};
  final received = <String, BigInt>{};
  final sent = <String, BigInt>{};
  void add(Map<String, BigInt> map, String key, String amount) =>
      map[key] = (map[key] ?? BigInt.zero) + parseMoney(amount);

  for (final e in expenses) {
    if (!e.counts) continue;
    final s = e.summary;
    if (s.status != 'ACTIVE' && s.status != 'LOCKED') continue;
    add(paid, s.paidByMemberId, s.amount);
    for (final share in s.shares) {
      add(owed, share.groupMemberId, share.amount);
    }
  }
  for (final st in settlements) {
    if (st.status != 'COMPLETED') continue;
    add(sent, st.payerMemberId, st.amount);
    add(received, st.payeeMemberId, st.amount);
  }

  Map<String, String> asStrings(Map<String, BigInt> m) => m.map((k, v) => MapEntry(k, formatMoney(v)));
  return computeBalances(
    BalanceInputs(paid: asStrings(paid), owed: asStrings(owed), received: asStrings(received), sent: asStrings(sent)),
  );
}

/// So hai bảng số dư, coi thành viên vắng mặt là 0 (server không trả người chưa có giao dịch).
bool sameBalances(Map<String, String> a, Map<String, String> b) {
  Map<String, BigInt> nonZero(Map<String, String> m) => {
        for (final e in m.entries)
          if (parseMoney(e.value, allowNegative: true) != BigInt.zero) e.key: parseMoney(e.value, allowNegative: true),
      };
  final x = nonZero(a);
  final y = nonZero(b);
  return x.length == y.length && x.entries.every((e) => y[e.key] == e.value);
}

class GroupFinanceSummary {
  const GroupFinanceSummary({
    required this.totalSpent,
    required this.expenseCount,
    required this.latestSpentAt,
    required this.balances,
    required this.memberIdByUserId,
    required this.synced,
    this.expenses = const [],
  });

  final String totalSpent;
  final int expenseCount;
  final DateTime? latestSpentAt;
  final Map<String, String> balances;
  final Map<String, String> memberIdByUserId;

  /// false = nhóm chưa từng đồng bộ thành công trên máy này — các con số trên là 0 giả.
  final bool synced;

  /// Các khoản chi đang tính vào số liệu (ACTIVE/LOCKED, bỏ khoản bị từ chối và khoản chờ xóa).
  final List<ExpenseSummary> expenses;

  String balanceOfUser(String? userId) {
    final memberId = userId == null ? null : memberIdByUserId[userId];
    return memberId == null ? '0' : (balances[memberId] ?? '0');
  }

  /// Phần chia cho [userId] trong từng khoản chi — số mình phải gánh, không phải số mình đứng ra trả.
  Iterable<(DateTime, BigInt)> sharesOfUser(String? userId) sync* {
    final memberId = userId == null ? null : memberIdByUserId[userId];
    if (memberId == null) return;
    for (final e in expenses) {
      for (final share in e.shares) {
        if (share.groupMemberId == memberId) yield (e.spentAt, parseMoney(share.amount));
      }
    }
  }

  /// Số [userId] đứng ra trả trong từng khoản chi (cả phần trả hộ người khác).
  Iterable<(DateTime, BigInt)> paymentsOfUser(String? userId) sync* {
    final memberId = userId == null ? null : memberIdByUserId[userId];
    if (memberId == null) return;
    for (final e in expenses) {
      if (e.paidByMemberId == memberId) yield (e.spentAt, parseMoney(e.amount));
    }
  }
}

GroupFinanceSummary summarizeGroup(
  List<CachedExpense> expenses,
  List<CachedSettlement> settlements, {
  required List<GroupMember> members,
  required bool synced,
}) {
  final live = expenses
      .where((e) => e.counts && (e.summary.status == 'ACTIVE' || e.summary.status == 'LOCKED'))
      .toList();
  DateTime? latest;
  for (final e in live) {
    if (latest == null || e.summary.spentAt.isAfter(latest)) latest = e.summary.spentAt;
  }
  return GroupFinanceSummary(
    totalSpent: sumAmounts(live),
    expenseCount: live.length,
    latestSpentAt: latest,
    balances: computeGroupBalances(expenses, settlements),
    memberIdByUserId: {for (final m in members) m.userId: m.id},
    synced: synced,
    expenses: [for (final e in live) e.summary],
  );
}
