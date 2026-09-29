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
