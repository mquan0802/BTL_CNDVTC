import '../../../core/money/money.dart';

/// Dòng "Bạn nợ" / "Bạn cần nhận" hiện dưới mỗi khoản chi trong danh sách,
/// tính thuần từ một khoản chi — không liên quan tới số dư tổng của cả nhóm
/// (tab Số dư). Trả null nếu khoản chi này không liên quan gì tới tôi (tôi
/// không phải người trả và không có phần chia — trường hợp trả hộ người khác).
String? debtLabelForMe({
  required bool amIPayer,
  required String amount,
  required String? myShare,
}) {
  if (amIPayer) {
    final receivable = parseMoney(amount) - parseMoney(myShare ?? '0');
    if (receivable <= BigInt.zero) return null;
    return 'Bạn cần nhận: ${formatMoney(receivable)}đ';
  }

  if (myShare == null || parseMoney(myShare) == BigInt.zero) return null;
  return 'Bạn nợ: $myShaređ';
}
