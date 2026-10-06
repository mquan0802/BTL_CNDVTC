import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/money/money.dart';
import 'package:group_expense/features/expenses/domain/split_method.dart';

void main() {
  group('buildSplitPayload', () {
    test('EQUAL: gửi participants đúng danh sách đã chọn', () {
      final payload = buildSplitPayload(
        method: SplitMethod.equal,
        participants: ['m1', 'm2', 'm3'],
      );
      expect(payload, {
        'kind': 'EQUAL',
        'participants': ['m1', 'm2', 'm3'],
      });
    });

    test('EXACT: gửi amounts đúng map string', () {
      final payload = buildSplitPayload(
        method: SplitMethod.exact,
        amounts: {'m1': '50000', 'm2': '70000'},
      );
      expect(payload, {
        'kind': 'EXACT',
        'amounts': {'m1': '50000', 'm2': '70000'},
      });
    });

    test('PERCENTAGE: gửi percents đúng map double', () {
      final payload = buildSplitPayload(
        method: SplitMethod.percentage,
        percents: {'m1': 60, 'm2': 40},
      );
      expect(payload, {
        'kind': 'PERCENTAGE',
        'percents': {'m1': 60, 'm2': 40},
      });
    });

    test('SHARE: gửi shares đúng map số tiền string', () {
      final payload = buildSplitPayload(
        method: SplitMethod.share,
        shares: {'m1': '20000', 'm2': '30000'},
      );
      expect(payload, {
        'kind': 'SHARE',
        'shares': {'m1': '20000', 'm2': '30000'},
      });
    });
  });

  group('toSplitInput', () {
    test('EQUAL: dựng đúng EqualSplit để tính preview bằng computeShares', () {
      final input = toSplitInput(method: SplitMethod.equal, participants: ['m1', 'm2', 'm3']);
      final result = computeShares('100000', 'm1', input);
      expect(result, {'m1': '33334', 'm2': '33333', 'm3': '33333'});
    });

    test('EQUAL trả hộ: payer không trong danh sách, phần dư dồn người đầu (QT-04)', () {
      final input = toSplitInput(method: SplitMethod.equal, participants: ['m2', 'm3', 'm4']);
      final result = computeShares('100000', 'm1', input);
      expect(result, {'m2': '33334', 'm3': '33333', 'm4': '33333'});
    });
  });

  group('roundingNoteFor', () {
    test('EQUAL, payer không trong danh sách, có phần dư → có chú thích cho người đầu', () {
      final shares = {'m2': '33334', 'm3': '33333', 'm4': '33333'};
      final note = roundingNoteFor(
        method: SplitMethod.equal,
        payerId: 'm1',
        orderedParticipantIds: ['m2', 'm3', 'm4'],
        computedShares: shares,
        totalAmount: '100000',
      );
      expect(note, isNotNull);
      expect(note, contains('1'));
    });

    test('EQUAL, payer không trong danh sách, chia hết → không có chú thích', () {
      final shares = {'m2': '45000', 'm3': '45000'};
      final note = roundingNoteFor(
        method: SplitMethod.equal,
        payerId: 'm1',
        orderedParticipantIds: ['m2', 'm3'],
        computedShares: shares,
        totalAmount: '90000',
      );
      expect(note, isNull);
    });

    test('EQUAL, payer nằm trong danh sách → không cần chú thích (đúng quy tắc gốc)', () {
      final shares = {'m1': '33334', 'm2': '33333', 'm3': '33333'};
      final note = roundingNoteFor(
        method: SplitMethod.equal,
        payerId: 'm1',
        orderedParticipantIds: ['m1', 'm2', 'm3'],
        computedShares: shares,
        totalAmount: '100000',
      );
      expect(note, isNull);
    });

    test('EXACT → luôn null, người dùng tự gõ số tiền, không có khái niệm làm tròn', () {
      final note = roundingNoteFor(
        method: SplitMethod.exact,
        payerId: 'm1',
        orderedParticipantIds: ['m2', 'm3'],
        computedShares: {'m2': '50000', 'm3': '50000'},
        totalAmount: '100000',
      );
      expect(note, isNull);
    });
  });
}
