import 'dart:math';

/// Dữ liệu thống kê trên Home — người dùng chọn một trong dropdown.
enum SpendingChartKind {
  mine('Riêng của tôi'),
  group('Theo nhóm'),
  paidVsShare('Đã trả & phần của bạn');

  const SpendingChartKind(this.label);

  final String label;
}

/// Kiểu vẽ cho dữ liệu đã chọn.
enum SpendingChartStyle {
  column('Cột'),
  bar('Thanh ngang'),
  pie('Tròn');

  const SpendingChartStyle(this.label);

  final String label;
}

/// Khoảng thời gian của biểu đồ thống kê trên Home.
enum SpendingPeriod {
  week('Tuần', 'Tuần này'),
  month('Tháng', 'Tháng này'),
  year('Năm', 'Năm nay');

  const SpendingPeriod(this.label, this.caption);

  final String label;
  final String caption;
}

class SpendingBar {
  const SpendingBar(this.label, this.amount, {this.current = false});

  final String label;
  final BigInt amount;

  /// Cột chứa hôm nay — tô đậm hơn các cột khác.
  final bool current;
}

/// Gom phần chi của tôi ([shares]: thời điểm chi, số tiền) thành các cột của kỳ hiện tại theo giờ máy:
/// tuần = 7 ngày T2→CN, tháng = từng 7 ngày (1–7, 8–14, …), năm = 12 tháng. Khoản ngoài kỳ bị bỏ.
List<SpendingBar> spendingBars(Iterable<(DateTime, BigInt)> shares, SpendingPeriod period, DateTime now) {
  final List<String> labels;
  final int current;
  final int Function(DateTime at) indexOf;
  switch (period) {
    case SpendingPeriod.week:
      // So ngày theo UTC để phép trừ không lệch giờ đổi mùa.
      final monday = DateTime.utc(now.year, now.month, now.day - (now.weekday - 1));
      labels = const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
      current = now.weekday - 1;
      indexOf = (at) => DateTime.utc(at.year, at.month, at.day).difference(monday).inDays;
    case SpendingPeriod.month:
      final days = DateTime.utc(now.year, now.month + 1, 0).day;
      labels = [for (var s = 1; s <= days; s += 7) '$s–${min(s + 6, days)}'];
      current = (now.day - 1) ~/ 7;
      indexOf = (at) => at.year == now.year && at.month == now.month ? (at.day - 1) ~/ 7 : -1;
    case SpendingPeriod.year:
      labels = [for (var m = 1; m <= 12; m++) 'Th$m'];
      current = now.month - 1;
      indexOf = (at) => at.year == now.year ? at.month - 1 : -1;
  }
  final sums = List.filled(labels.length, BigInt.zero);
  for (final (at, amount) in shares) {
    final i = indexOf(at.toLocal());
    if (i >= 0 && i < sums.length) sums[i] += amount;
  }
  return [for (var i = 0; i < labels.length; i++) SpendingBar(labels[i], sums[i], current: i == current)];
}

/// Tổng các khoản rơi vào kỳ hiện tại.
BigInt periodTotal(Iterable<(DateTime, BigInt)> entries, SpendingPeriod period, DateTime now) =>
    spendingBars(entries, period, now).fold(BigInt.zero, (sum, b) => sum + b.amount);

/// Mỗi nhóm một cột (tên nhóm, tổng trong kỳ), lớn trước; nhóm không chi gì trong kỳ bị bỏ.
List<SpendingBar> groupBars(
  Iterable<(String, Iterable<(DateTime, BigInt)>)> byGroup,
  SpendingPeriod period,
  DateTime now,
) =>
    [
      for (final (name, entries) in byGroup)
        if (periodTotal(entries, period, now) case final total when total > BigInt.zero) SpendingBar(name, total),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

/// Lát của biểu đồ tròn: bỏ phần 0 đ, lớn trước, quá [max] lát thì gộp phần nhỏ thành "Khác"
/// (bảng màu phân loại chỉ có 8 màu — không lặp màu).
List<SpendingBar> pieSlices(List<SpendingBar> bars, {int max = 8}) {
  final sorted = [for (final b in bars) if (b.amount > BigInt.zero) b]..sort((a, b) => b.amount.compareTo(a.amount));
  if (sorted.length <= max) return sorted;
  final rest = sorted.skip(max - 1).fold(BigInt.zero, (sum, b) => sum + b.amount);
  return [...sorted.take(max - 1), SpendingBar('Khác', rest)];
}
