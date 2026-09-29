import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/expenses/domain/debt_label.dart';

void main() {
  group('debtLabelForMe', () {
    test('tôi là người trả, có người khác chịu → Cần nhận phần còn lại', () {
      final label = debtLabelForMe(amIPayer: true, amount: '100000', myShare: '50000');
      expect(label, 'Bạn cần nhận: 50000đ');
    });

    test('tôi là người trả và tự chịu hết (không ai khác) → không hiện dòng', () {
      final label = debtLabelForMe(amIPayer: true, amount: '100000', myShare: '100000');
      expect(label, isNull);
    });

    test('tôi không phải người trả, có phần chia → Nợ đúng phần đó', () {
      final label = debtLabelForMe(amIPayer: false, amount: '100000', myShare: '33333');
      expect(label, 'Bạn nợ: 33333đ');
    });

    test('tôi không phải người trả và không có phần chia (trả hộ người khác) → không hiện dòng', () {
      final label = debtLabelForMe(amIPayer: false, amount: '100000', myShare: null);
      expect(label, isNull);
    });

    test('tôi trả hộ hoàn toàn (myShare null vì không nằm trong shares) → Cần nhận toàn bộ', () {
      final label = debtLabelForMe(amIPayer: true, amount: '100000', myShare: null);
      expect(label, 'Bạn cần nhận: 100000đ');
    });
  });
}
