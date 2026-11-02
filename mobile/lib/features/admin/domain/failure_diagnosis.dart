import '../data/bank_rules_admin_service.dart';
import 'amount_pattern.dart';

enum SampleKind { credit, debit }

/// Vì sao một thông báo PARSE_FAILED không đọc được, và nên dùng nó làm mẫu cho chiều nào (null = không gợi ý).
class FailureDiagnosis {
  const FailureDiagnosis(this.message, {this.useAs});

  final String message;
  final SampleKind? useAs;
}

/// Đoán ngay trên app, bằng chính quy tắc admin đang thấy — không cần máy chủ lưu lý do chi tiết.
FailureDiagnosis diagnoseFailure(String? rawText, BankRule rule) {
  if (rawText == null) {
    return const FailureDiagnosis('Nội dung đã bị xoá theo hạn lưu trữ — không đoán được nguyên nhân.');
  }
  if (!rule.enabled) {
    return const FailureDiagnosis('Quy tắc này đang tắt nên máy chủ không đọc thông báo của ngân hàng này.');
  }
  final debitPattern = rule.debitAmountPattern;
  if (_matches(rule.creditAmountPattern, rawText) || (debitPattern != null && _matches(debitPattern, rawText))) {
    return const FailureDiagnosis('Quy tắc hiện tại đã đọc được thông báo này — bấm Xử lý lại.');
  }
  if (suggestAmountPattern(rawText, credit: false) != null) {
    return FailureDiagnosis(
      debitPattern == null
          ? 'Đây là thông báo tiền ra, nhưng quy tắc chưa có mẫu tiền ra.'
          : 'Thông báo tiền ra không khớp mẫu tiền ra hiện tại — có thể ngân hàng đã đổi định dạng.',
      useAs: SampleKind.debit,
    );
  }
  if (suggestAmountPattern(rawText, credit: true) != null) {
    return const FailureDiagnosis(
      'Thông báo tiền vào không khớp mẫu tiền vào hiện tại — có thể ngân hàng đã đổi định dạng.',
      useAs: SampleKind.credit,
    );
  }
  return const FailureDiagnosis('Không tìm thấy số tiền có dấu +/- — cần nhập regex tay.');
}

/// Regex do admin nhập có thể hỏng cú pháp — coi như không khớp thay vì làm vỡ màn hình.
bool _matches(String pattern, String text) {
  try {
    return RegExp(pattern).hasMatch(text);
  } on FormatException {
    return false;
  }
}
