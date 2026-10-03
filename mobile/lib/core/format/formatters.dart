/// Hiển thị gọn cho chỗ chật (thẻ, nhãn): từ 1.000 đ trở lên đổi sang đơn vị nghìn.
/// VD 6.000.000 → `6000k`, 350.000 → `350k`. Dưới 1.000 đ giữ nguyên `x đ`.
/// Phần lẻ dưới 1k bị cắt bỏ — chỉ dùng cho số tóm tắt, không dùng cho số tiền cần chính xác.
String formatVndCompact(String moneyString) {
  final value = BigInt.parse(moneyString);
  final abs = value.abs();
  final body = abs < BigInt.from(1000) ? '$abs đ' : '${abs ~/ BigInt.from(1000)}k';
  return '${value.isNegative ? '-' : ''}$body';
}

/// Như [formatVndForDisplay] nhưng luôn có dấu: `+` cho số dương, `-` cho số âm.
String formatVndSigned(String moneyString) {
  final value = BigInt.parse(moneyString);
  final formatted = formatVndForDisplay(moneyString);
  return value > BigInt.zero ? '+$formatted' : formatted;
}

/// Như [formatVndCompact] nhưng luôn có dấu: `+` cho số dương, `-` cho số âm.
String formatVndCompactSigned(String moneyString) {
  final value = BigInt.parse(moneyString);
  final compact = formatVndCompact(moneyString);
  return value > BigInt.zero ? '+$compact' : compact;
}

String formatVndForDisplay(String moneyString) {
  final value = BigInt.parse(moneyString);
  final isNegative = value.isNegative;
  final digits = value.abs().toString();
  final groups = <String>[];

  for (var end = digits.length; end > 0; end -= 3) {
    final start = end - 3 < 0 ? 0 : end - 3;
    groups.insert(0, digits.substring(start, end));
  }

  return '${isNegative ? '-' : ''}${groups.join('.')} đ';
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

  if (daysAgo == 0) return 'Hôm nay $hour:$minute';
  if (daysAgo == 1) return 'Hôm qua $hour:$minute';
  return '$daysAgo ngày trước';
}
