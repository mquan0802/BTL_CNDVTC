import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/balances/domain/max_payable.dart';

void main() {
  test('hai số dư bằng 0 → trần 0', () {
    expect(maxPayableAmount('0', '0'), '0');
  });

  test('payer nợ 50.000, payee được nhận 100.000 → trần 50.000', () {
    expect(maxPayableAmount('-50000', '100000'), '50000');
  });

  test('payer nợ 50.000, payee được nhận 30.000 → trần 30.000', () {
    expect(maxPayableAmount('-50000', '30000'), '30000');
  });

  test('payer không nợ (số dư dương) → trần 0', () {
    expect(maxPayableAmount('20000', '100000'), '0');
  });
}
