import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/format/formatters.dart';

void main() {
  group('formatVndCompact', () {
    test('từ 1.000 đ trở lên đổi sang nghìn (k)', () {
      expect(formatVndCompact('6000000'), '6000k');
      expect(formatVndCompact('350000'), '350k');
      expect(formatVndCompact('1000'), '1k');
    });

    test('giữ dấu âm', () {
      expect(formatVndCompact('-120000'), '-120k');
    });

    test('dưới 1.000 đ giữ nguyên', () {
      expect(formatVndCompact('0'), '0 đ');
      expect(formatVndCompact('999'), '999 đ');
    });

    test('phần lẻ dưới 1k bị cắt bỏ', () {
      expect(formatVndCompact('1234567'), '1234k');
    });
  });

  group('formatVndCompactSigned', () {
    test('dương có dấu +, âm giữ dấu -, 0 không dấu', () {
      expect(formatVndCompactSigned('350000'), '+350k');
      expect(formatVndCompactSigned('-120000'), '-120k');
      expect(formatVndCompactSigned('0'), '0 đ');
    });
  });
}
