import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/expenses/domain/split_method.dart';
import 'package:group_expense/features/recurring/domain/recurring_models.dart';

PendingRecurringRun pending(String id, String groupId) => PendingRecurringRun(
      id: id,
      ruleId: 'r-$id',
      groupId: groupId,
      title: 'Tiền điện',
      periodKey: 'k',
      scheduledFor: DateTime.utc(2026, 12, 1),
      amount: null,
    );

void main() {
  test('vietnamIso dựng giờ VN từ ngày + giờ người dùng chọn, không quy đổi múi giờ máy', () {
    expect(vietnamIso(DateTime(2026, 12, 5), 20, 0), '2026-12-05T20:00:00+07:00');
    expect(vietnamIso(DateTime(2027, 1, 9), 7, 5), '2027-01-09T07:05:00+07:00');
  });

  test('dateKey ra YYYY-MM-DD', () {
    expect(dateKey(DateTime(2027, 6, 30)), '2027-06-30');
  });

  test('lịch nhắc nợ không có lựa chọn hằng ngày', () {
    expect(cadencesFor(kindDebtReminder), isNot(contains('DAILY')));
    expect(cadencesFor(kindExpense), contains('DAILY'));
  });

  test('khoản cần xác nhận số tiền không chia theo số tiền cố định', () {
    expect(splitMethodsFor(requiresConfirmation: true), isNot(contains(SplitMethod.exact)));
    expect(splitMethodsFor(requiresConfirmation: false), contains(SplitMethod.exact));
  });

  test('pendingOfGroup chỉ giữ kỳ chờ của nhóm đang xem', () {
    final result = pendingOfGroup([pending('1', 'g1'), pending('2', 'g2'), pending('3', 'g1')], 'g1');
    expect(result.map((p) => p.id), ['1', '3']);
  });

  test('tạo lịch nhắc nợ: chỉ gửi tên, chu kỳ, giờ chạy, ngày kết thúc', () {
    final payload = buildRulePayload(
      isCreate: true,
      kind: kindDebtReminder,
      title: 'Nhắc nợ mùng 5',
      cadence: 'MONTHLY',
      nextRunAt: '2026-12-05T20:00:00+07:00',
      endsOn: null,
      requiresConfirmation: true,
      amount: '1000',
      paidByMemberId: 'm1',
      split: const {'kind': 'EQUAL', 'participants': ['m1']},
    );

    expect(payload, {
      'kind': 'DEBT_REMINDER',
      'title': 'Nhắc nợ mùng 5',
      'cadence': 'MONTHLY',
      'nextRunAt': '2026-12-05T20:00:00+07:00',
      'endsOn': null,
    });
  });

  test('sửa khoản chi không đổi lịch: không gửi kind, không gửi nextRunAt, gửi endsOn null để xoá', () {
    final payload = buildRulePayload(
      isCreate: false,
      kind: kindExpense,
      title: 'Tiền nhà',
      cadence: 'MONTHLY',
      nextRunAt: null,
      endsOn: null,
      requiresConfirmation: false,
      amount: '4000000',
      paidByMemberId: 'm1',
      split: const {'kind': 'EQUAL', 'participants': ['m1', 'm2']},
    );

    expect(payload.containsKey('kind'), isFalse);
    expect(payload.containsKey('nextRunAt'), isFalse);
    expect(payload['endsOn'], isNull);
    expect(payload.containsKey('endsOn'), isTrue);
    expect(payload['amount'], '4000000');
    expect(payload['paidByMemberId'], 'm1');
    expect(payload['requiresConfirmation'], isFalse);
    expect(payload['defaultSplit'], {'kind': 'EQUAL', 'participants': ['m1', 'm2']});
  });

  test('khoản cần xác nhận để trống số tiền thì gửi amount null', () {
    final payload = buildRulePayload(
      isCreate: true,
      kind: kindExpense,
      title: 'Tiền điện',
      cadence: 'MONTHLY',
      nextRunAt: '2026-12-01T08:00:00+07:00',
      endsOn: '2027-06-30',
      requiresConfirmation: true,
      amount: '',
      paidByMemberId: 'm1',
      split: const {'kind': 'EQUAL', 'participants': ['m1']},
    );

    expect(payload['amount'], isNull);
    expect(payload['endsOn'], '2027-06-30');
  });

  test('RecurringRule.fromJson đọc trạng thái tạm dừng', () {
    final rule = RecurringRule.fromJson({
      'id': 'r1',
      'groupId': 'g1',
      'kind': 'EXPENSE',
      'title': 'Tiền nhà',
      'categoryId': null,
      'cadence': 'MONTHLY',
      'amount': '4000000',
      'defaultSplit': {'kind': 'EQUAL', 'participants': ['m1']},
      'paidByMemberId': 'm1',
      'requiresConfirmation': false,
      'isActive': true,
      'nextRunAt': '2026-12-01T01:00:00.000Z',
      'endsOn': '2027-06-30',
      'pausedAt': '2026-11-10T03:00:00.000Z',
      'pauseReason': 'Thành viên x đã rời nhóm',
    });

    expect(rule.isPaused, isTrue);
    expect(rule.pauseReason, 'Thành viên x đã rời nhóm');
    expect(rule.endsOn, '2027-06-30');
    expect(rule.nextRunAt, DateTime.utc(2026, 12, 1, 1));
  });
}
