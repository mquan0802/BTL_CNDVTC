import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/format/formatters.dart';

void main() {
  group('formatVndCompact', () {
    test('dưới 1 triệu: nghìn (k), làm tròn chứ không cắt', () {
      expect(formatVndCompact('350000'), '350k');
      expect(formatVndCompact('1000'), '1k');
      expect(formatVndCompact('33334'), '33k');
      expect(formatVndCompact('1999'), '2k');
    });

    test('từ 1 triệu: "tr" một chữ số lẻ, dấu phẩy thập phân, chấm ngăn nghìn', () {
      expect(formatVndCompact('6000000'), '6 tr');
      expect(formatVndCompact('12500000'), '12,5 tr');
      expect(formatVndCompact('1234567'), '1,2 tr');
      expect(formatVndCompact('999600'), '1 tr');
      expect(formatVndCompact('9007199254740993'), '9.007.199.254,7 tr');
    });

    test('giữ dấu âm', () {
      expect(formatVndCompact('-120000'), '-120k');
    });

    test('dưới 1.000 đ giữ nguyên', () {
      expect(formatVndCompact('0'), '0 đ');
      expect(formatVndCompact('999'), '999 đ');
    });
  });

  test('formatVndForDisplay: chấm ngăn nghìn, giữ dấu âm', () {
    expect(formatVndForDisplay('12500000'), '12.500.000 đ');
    expect(formatVndForDisplay('-33334'), '-33.334 đ');
  });

  test('formatActivityTime: ngày tương lai hiện ngày giờ cụ thể, không ra "-1 ngày trước"', () {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    expect(formatActivityTime(tomorrow), formatDateTimeForDisplay(tomorrow));
  });
}
