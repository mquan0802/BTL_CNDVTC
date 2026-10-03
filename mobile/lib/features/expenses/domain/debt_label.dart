import '../../../core/money/money.dart';

/// Phần ròng của tôi trong một khoản chi: dương = tôi được nhận lại, âm = tôi phải trả.
class MyNetShare {
  const MyNetShare({required this.amount, required this.label});

  /// MoneyString có dấu.
  final String amount;

  /// "Bạn cần nhận" hoặc "Bạn nợ".
  final String label;
}

/// Tính thuần từ một khoản chi — không liên quan tới số dư tổng của cả nhóm
/// (tab Số dư). Trả null nếu khoản chi này không liên quan gì tới tôi: tôi trả và
/// tự chịu hết, hoặc tôi không phải người trả và không có phần chia (trả hộ người khác).
MyNetShare? myNetForExpense({
  required bool amIPayer,
  required String amount,
  required String? myShare,
}) {
  if (amIPayer) {
    final receivable = parseMoney(amount) - parseMoney(myShare ?? '0');
    if (receivable <= BigInt.zero) return null;
    return MyNetShare(amount: formatMoney(receivable), label: 'Bạn cần nhận');
  }

  if (myShare == null || parseMoney(myShare) == BigInt.zero) return null;
  return MyNetShare(amount: '-$myShare', label: 'Bạn nợ');
}
