import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/expenses/domain/debt_label.dart';

void main() {
  group('myNetForExpense', () {
    test('tôi là người trả, có người khác chịu → dương, Bạn cần nhận phần còn lại', () {
      final net = myNetForExpense(amIPayer: true, amount: '100000', myShare: '50000');
      expect(net?.amount, '50000');
      expect(net?.label, 'Bạn cần nhận');
    });

    test('tôi là người trả và tự chịu hết (không ai khác) → không hiện', () {
      expect(myNetForExpense(amIPayer: true, amount: '100000', myShare: '100000'), isNull);
    });

    test('tôi không phải người trả, có phần chia → âm, Bạn nợ đúng phần đó', () {
      final net = myNetForExpense(amIPayer: false, amount: '100000', myShare: '33333');
      expect(net?.amount, '-33333');
      expect(net?.label, 'Bạn nợ');
    });

    test('tôi không phải người trả và không có phần chia (trả hộ người khác) → không hiện', () {
      expect(myNetForExpense(amIPayer: false, amount: '100000', myShare: null), isNull);
    });

    test('tôi trả hộ hoàn toàn (myShare null) → Bạn cần nhận toàn bộ', () {
      final net = myNetForExpense(amIPayer: true, amount: '100000', myShare: null);
      expect(net?.amount, '100000');
    });
  });
}
