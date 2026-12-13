import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/home/domain/spending_stats.dart';

void main() {
  // Thứ Tư 09/12/2026.
  final now = DateTime(2026, 12, 9, 15);
  (DateTime, BigInt) at(DateTime t, int amount) => (t, BigInt.from(amount));
  List<int> amounts(List<SpendingBar> bars) => [for (final b in bars) b.amount.toInt()];

  test('tuần: 7 cột T2→CN, bỏ khoản tuần trước/tuần sau, cột hôm nay là current', () {
    final bars = spendingBars([
      at(DateTime(2026, 12, 7, 8), 100), // T2
      at(DateTime(2026, 12, 9, 1), 50),
      at(DateTime(2026, 12, 9, 23, 59), 25),
      at(DateTime(2026, 12, 13, 22), 10), // CN
      at(DateTime(2026, 12, 6, 23), 999), // CN tuần trước
      at(DateTime(2026, 12, 14), 999), // T2 tuần sau
    ], SpendingPeriod.week, now);

    expect([for (final b in bars) b.label], ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN']);
    expect(amounts(bars), [100, 0, 75, 0, 0, 0, 10]);
    expect([for (final b in bars) b.current], [false, false, true, false, false, false, false]);
  });

  test('tháng: cột 7 ngày theo số ngày của tháng, bỏ tháng khác', () {
    final bars = spendingBars([
      at(DateTime(2026, 12, 1), 1),
      at(DateTime(2026, 12, 8), 2),
      at(DateTime(2026, 12, 31), 3),
      at(DateTime(2026, 11, 30), 999),
      at(DateTime(2025, 12, 5), 999),
    ], SpendingPeriod.month, now);

    expect([for (final b in bars) b.label], ['1–7', '8–14', '15–21', '22–28', '29–31']);
    expect(amounts(bars), [1, 2, 0, 0, 3]);
    expect(bars[1].current, isTrue);

    final feb = spendingBars(const [], SpendingPeriod.month, DateTime(2026, 2, 10));
    expect([for (final b in feb) b.label], ['1–7', '8–14', '15–21', '22–28']);
  });

  test('năm: 12 tháng của năm hiện tại', () {
    final bars = spendingBars([
      at(DateTime(2026, 1, 1), 5),
      at(DateTime(2026, 12, 31, 23), 7),
      at(DateTime(2025, 12, 31), 999),
    ], SpendingPeriod.year, now);

    expect(bars.length, 12);
    expect(bars.first.label, 'Th1');
    expect(amounts(bars), [5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 7]);
    expect(bars.last.current, isTrue);
  });

  test('theo nhóm: tổng trong kỳ, lớn trước, bỏ nhóm 0 đ', () {
    final bars = groupBars([
      ('A', [at(DateTime(2026, 12, 8), 10), at(DateTime(2026, 11, 1), 999)]),
      ('B', [at(DateTime(2026, 12, 9), 30)]),
      ('C', [at(DateTime(2025, 1, 1), 5)]),
    ], SpendingPeriod.month, now);

    expect([for (final b in bars) b.label], ['B', 'A']);
    expect(amounts(bars), [30, 10]);
  });

  test('lát tròn: bỏ 0 đ, lớn trước, quá 8 lát thì gộp phần nhỏ thành Khác', () {
    final bars = [
      for (var i = 1; i <= 10; i++) SpendingBar('L$i', BigInt.from(i)),
      SpendingBar('Không', BigInt.zero),
    ];
    final slices = pieSlices(bars);

    expect([for (final s in slices) s.label], ['L10', 'L9', 'L8', 'L7', 'L6', 'L5', 'L4', 'Khác']);
    expect(slices.last.amount, BigInt.from(1 + 2 + 3));
    expect(pieSlices(bars.take(3).toList()).length, 3);
  });
}
