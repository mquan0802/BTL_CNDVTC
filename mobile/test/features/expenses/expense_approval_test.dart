import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/expenses/data/expenses_service.dart';
import 'package:group_expense/features/expenses/domain/expense_approval.dart';

ExpenseSummary _expense(String status, List<Map<String, dynamic>> approvals) => ExpenseSummary.fromJson({
      'id': 'e1',
      'title': 'Ăn trưa',
      'amount': '90000',
      'paidByMemberId': 'a',
      'createdByUserId': 'u-a',
      'spentAt': '2026-12-11T00:00:00.000Z',
      'status': status,
      'shares': [
        {'groupMemberId': 'a', 'amount': '45000'},
        {'groupMemberId': 'b', 'amount': '45000'},
      ],
      'approvals': approvals,
    });

void main() {
  test('ĐT-01/02: chỉ người tạo cần đồng thuận → ACTIVE, có người khác → PENDING_APPROVAL', () {
    expect(approvalStatusFor(paidByMemberId: 'a', shares: {'a': '100'}, creatorMemberId: 'a'), 'ACTIVE');
    expect(approvalStatusFor(paidByMemberId: 'a', shares: {'a': '50', 'b': '50'}, creatorMemberId: 'a'),
        'PENDING_APPROVAL');
    expect(approvalStatusFor(paidByMemberId: 'b', shares: {'a': '100'}, creatorMemberId: 'a'), 'PENDING_APPROVAL');
  });

  test('ĐT-01: phần chia 0đ không cần đồng thuận', () {
    expect(approvalStatusFor(paidByMemberId: 'a', shares: {'a': '100', 'b': '0'}, creatorMemberId: 'a'), 'ACTIVE');
  });

  test('đọc approvals từ JSON; thiếu trường → rỗng', () {
    final e = _expense('PENDING_APPROVAL', [
      {'memberId': 'b', 'decision': 'REJECTED', 'reason': 'Sai tiền', 'decidedAt': null},
    ]);
    expect(e.approvals.single.reason, 'Sai tiền');
    final json = <String, dynamic>{
      'id': 'e2',
      'title': 't',
      'amount': '1',
      'paidByMemberId': 'a',
      'createdByUserId': 'u',
      'spentAt': '2026-12-11T00:00:00.000Z',
      'status': 'ACTIVE',
      'shares': <dynamic>[],
    };
    expect(ExpenseSummary.fromJson(json).approvals, isEmpty);
  });

  test('canDecide / awaitsMyDecision', () {
    final pending = _expense('PENDING_APPROVAL', [
      {'memberId': 'a', 'decision': 'APPROVED'},
      {'memberId': 'b', 'decision': 'PENDING'},
    ]);
    expect(canDecide(pending, 'b'), isTrue);
    expect(awaitsMyDecision(pending, 'b'), isTrue);
    expect(awaitsMyDecision(pending, 'a'), isFalse);
    expect(canDecide(pending, 'c'), isFalse);
    expect(canDecide(pending, 'a'), isFalse, reason: 'đã đồng thuận (người tạo) thì không hiện nút');

    final active = _expense('ACTIVE', [
      {'memberId': 'b', 'decision': 'APPROVED'},
    ]);
    expect(canDecide(active, 'b'), isFalse);
  });
}
