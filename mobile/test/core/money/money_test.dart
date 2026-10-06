import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/money/money.dart';

void main() {
  late Map<String, dynamic> fixtures;

  setUpAll(() {
    final file = File('../contracts/money-fixtures.json');
    fixtures = jsonDecode(file.readAsStringSync());
  });

  group('Fixtures Vàng - parseMoney & isValidMoneyString', () {
    test('Chạy qua toàn bộ test cases từ money-fixtures.json', () {
      final list = fixtures['parseMoney'] as List;
      for (final testCase in list) {
        final allowNegative = testCase['allowNegative'] == true;
        final raw = testCase['input'] as String;
        final isValid = testCase['isValid'] as bool;

        final valid = isValidMoneyString(raw, allowNegative: allowNegative);
        expect(valid, isValid, reason: testCase['description']);

        if (isValid) {
          final parsed = parseMoney(raw, allowNegative: allowNegative);
          expect(formatMoney(parsed), testCase['expected']);
        } else {
          expect(() => parseMoney(raw, allowNegative: allowNegative), throwsA(isA<FormatException>()));
        }
      }
    });
  });

  group('Fixtures Vàng - computeShares', () {
    test('Test cases hợp lệ', () {
      final list = fixtures['computeShares'] as List;
      for (final tc in list) {
        final total = tc['total'] as String;
        final payerId = tc['payerId'] as String;
        final inputMap = tc['input'] as Map<String, dynamic>;
        final kind = inputMap['kind'] as String;

        late SplitInput input;
        if (kind == 'EQUAL') {
          input = EqualSplit((inputMap['participants'] as List).cast<String>());
        } else if (kind == 'PERCENTAGE') {
          input = PercentageSplit((inputMap['percents'] as Map).cast<String, num>().map((k, v) => MapEntry(k, v.toDouble())));
        } else if (kind == 'SHARES') {
          input = SharesSplit((inputMap['shares'] as Map).cast<String, String>());
        } else if (kind == 'EXACT') {
          input = ExactSplit((inputMap['amounts'] as Map).cast<String, String>());
        }

        final res = computeShares(total, payerId, input);
        expect(res, Map<String, String>.from(tc['expected']), reason: tc['description']);
      }
    });

    test('Test cases lỗi validation', () {
      final list = fixtures['computeSharesValidationErrors'] as List;
      for (final tc in list) {
        final total = tc['total'] as String;
        final payerId = tc['payerId'] as String;
        final inputMap = tc['input'] as Map<String, dynamic>;
        final kind = inputMap['kind'] as String;

        late SplitInput input;
        if (kind == 'PERCENTAGE') {
          input = PercentageSplit((inputMap['percents'] as Map).cast<String, num>().map((k, v) => MapEntry(k, v.toDouble())));
        } else if (kind == 'EXACT') {
          input = ExactSplit((inputMap['amounts'] as Map).cast<String, String>());
        } else if (kind == 'SHARES') {
          input = SharesSplit((inputMap['shares'] as Map).cast<String, String>());
        }

        expect(() => computeShares(total, payerId, input), throwsA(isA<SplitValidationError>()), reason: tc['description']);
      }
    });
  });

  group('Fixtures Vàng - suggestSettlements', () {
    test('Chạy qua toàn bộ test cases netting', () {
      final list = fixtures['suggestSettlements'] as List;
      for (final tc in list) {
        final balances = (tc['balances'] as Map).cast<String, String>();
        final res = suggestSettlements(balances);
        final resJson = res.map((s) => s.toJson()).toList();
        expect(resJson, tc['expected'], reason: tc['description']);
      }
    });
  });

  group('Ca đối chứng đặc tả: Number Precision Limits', () {
    test('Số lớn hơn 2^53 (9007199254740993) giữ nguyên độ chính xác', () {
      const hugeStr = '9007199254740993';
      final parsedBigInt = parseMoney(hugeStr);
      expect(formatMoney(parsedBigInt), hugeStr);
    });
  });

  group('Property-Based Testing (Random 1.000 nhóm)', () {
    test('Tổng balances của mọi nhóm ngẫu nhiên luôn bằng 0', () {
      final rand = Random(42); // Fixed seed để nhất quán

      for (var i = 0; i < 1000; i++) {
        final totalAmount = rand.nextInt(1000000000) + 1000;
        final memberCount = rand.nextInt(5) + 2;
        final members = List.generate(memberCount, (idx) => 'u$idx');

        final totalStr = totalAmount.toString();
        final payerId = members[0];

        final shares = computeShares(
          totalStr,
          payerId,
          EqualSplit(members),
        );

        final balances = computeBalances(BalanceInputs(
          paid: {payerId: totalStr},
          owed: shares,
          received: {},
          sent: {},
        ));

        var sumBalances = BigInt.zero;
        for (final bStr in balances.values) {
          sumBalances += parseMoney(bStr, allowNegative: true);
        }

        expect(sumBalances, BigInt.zero);
      }
    });
  });
}