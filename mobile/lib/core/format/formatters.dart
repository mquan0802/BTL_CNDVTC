/// Hiển thị gọn cho số TÓM TẮT (tổng chi trên thẻ), làm tròn: dưới 1.000 đ giữ `x đ`;
/// dưới 1 triệu → nghìn (33.334 → `33k`, 1.999 → `2k`); từ 1 triệu → triệu, một chữ số lẻ
/// kiểu vi-VN (12.500.000 → `12,5 tr`, 6.000.000 → `6 tr`). Số tiền cần chính xác
/// (phải trả, tối đa, số dư, từng khoản chi) dùng [formatVndForDisplay].
String formatVndCompact(String moneyString) {
  final value = BigInt.parse(moneyString);
  final abs = value.abs();
  final thousands = (abs + BigInt.from(500)) ~/ BigInt.from(1000);
  final String body;
  if (abs < BigInt.from(1000)) {
    body = '$abs đ';
  } else if (thousands < BigInt.from(1000)) {
    body = '${thousands}k';
  } else {
    final tenths = (abs + BigInt.from(50000)) ~/ BigInt.from(100000);
    final whole = _groupThousands(tenths ~/ BigInt.from(10));
    final fraction = tenths % BigInt.from(10);
    body = fraction == BigInt.zero ? '$whole tr' : '$whole,$fraction tr';
  }
  return '${value.isNegative ? '-' : ''}$body';
}

/// Như [formatVndForDisplay] nhưng luôn có dấu: `+` cho số dương, `-` cho số âm.
String formatVndSigned(String moneyString) {
  final value = BigInt.parse(moneyString);
  final formatted = formatVndForDisplay(moneyString);
  return value > BigInt.zero ? '+$formatted' : formatted;
}

/// 1234567 → `1.234.567`.
String _groupThousands(BigInt value) {
  final digits = value.toString();
  final groups = <String>[];
  for (var end = digits.length; end > 0; end -= 3) {
    final start = end - 3 < 0 ? 0 : end - 3;
    groups.insert(0, digits.substring(start, end));
  }
  return groups.join('.');
}

String formatVndForDisplay(String moneyString) {
  final value = BigInt.parse(moneyString);
  return '${value.isNegative ? '-' : ''}${_groupThousands(value.abs())} đ';
}

String formatDateForDisplay(DateTime value) {
  final day = value.day.toString().padLeft(2, '0');
  final month = value.month.toString().padLeft(2, '0');
  return '$day/$month/${value.year}';
}

String formatDateTimeForDisplay(DateTime value) {
  final hour = value.hour.toString().padLeft(2, '0');
  final minute = value.minute.toString().padLeft(2, '0');
  return '${formatDateForDisplay(value)} $hour:$minute';
}

/// "Hôm nay 14:20" / "Hôm qua 20:15" / "3 ngày trước" — dùng cho dòng thời
/// gian hoạt động (nhật ký nhóm). So theo ngày lịch (local time), không phải
/// khoảng cách 24h, nên 23:59 hôm qua vẫn hiện "Hôm qua" chứ không phải "1 ngày trước".
String formatActivityTime(DateTime value) {
  final local = value.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final valueDay = DateTime(local.year, local.month, local.day);
  final daysAgo = today.difference(valueDay).inDays;

  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');

  // Ngày tương lai (đồng hồ lệch, dữ liệu cũ) — tránh "-1 ngày trước".
  if (daysAgo < 0) return formatDateTimeForDisplay(local);
  if (daysAgo == 0) return 'Hôm nay $hour:$minute';
  if (daysAgo == 1) return 'Hôm qua $hour:$minute';
  return '$daysAgo ngày trước';
}
