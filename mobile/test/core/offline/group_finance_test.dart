import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_finance.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';

CachedExpense _expense(String id, String paidBy, String amount, Map<String, String> shares, {String status = 'ACTIVE'}) =>
    CachedExpense.fromJson({
      'id': id,
      'title': id,
      'description': null,
      'amount': amount,
      'paidByMemberId': paidBy,
      'createdByUserId': 'u1',
      'spentAt': DateTime.utc(2026, 9, 1).toIso8601String(),
      'status': status,
      'shares': [
        for (final e in shares.entries) {'groupMemberId': e.key, 'amount': e.value},
      ],
    });

CachedSettlement _settlement(String payer, String payee, String amount, String status) =>
    CachedSettlement(id: '$payer-$payee-$status', payerMemberId: payer, payeeMemberId: payee, amount: amount, status: status);

void main() {
  test('số dư theo Mục 6.1: chỉ ACTIVE/LOCKED và thanh toán COMPLETED', () {
    final expenses = [
      _expense('e1', 'A', '90000', {'A': '30000', 'B': '30000', 'C': '30000'}),
      _expense('e2', 'B', '50000', {'B': '50000'}, status: 'DELETED'),
    ];
    final settlements = [
      _settlement('B', 'A', '30000', 'COMPLETED'),
      _settlement('C', 'A', '30000', 'PENDING'),
    ];
    final b = computeGroupBalances(expenses, settlements);
    expect(b['A'], '30000');
    expect(b['B'], '0');
    expect(b['C'], '-30000');
  });

  test('sameBalances bỏ qua thành viên số dư 0', () {
    expect(sameBalances({'A': '100', 'B': '0'}, {'A': '100'}), isTrue);
    expect(sameBalances({'A': '100'}, {'A': '99'}), isFalse);
    expect(sameBalances({'A': '100'}, {'A': '100', 'C': '-5'}), isFalse);
  });

  test('summarizeGroup: tổng chi, số khoản, khoản gần nhất, số dư theo userId', () {
    final members = [
      GroupMember(id: 'A', userId: 'uA', displayName: 'An', avatarUrl: null, role: 'OWNER', joinedAt: DateTime.utc(2026)),
    ];
    final s = summarizeGroup(
      [
        _expense('e1', 'A', '90000', {'A': '45000', 'B': '45000'}),
      ],
      const [],
      members: members,
      synced: true,
    );
    expect(s.totalSpent, '90000');
    expect(s.expenseCount, 1);
    expect(s.latestSpentAt, DateTime.utc(2026, 9, 1));
    expect(s.balanceOfUser('uA'), '45000');
    expect(s.balanceOfUser('khong-co'), '0');
  });
}
