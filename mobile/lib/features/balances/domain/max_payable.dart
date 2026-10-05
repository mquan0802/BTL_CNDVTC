import '../../../core/money/money.dart';

/// Trần số tiền được phép thanh toán giữa hai thành viên, bản sao của công thức server (G1-6 mục 5).
/// Chỉ để báo sớm trên máy; server vẫn kiểm cuối (QT-17).
String maxPayableAmount(String payerBalance, String payeeBalance) {
  final payerDebt = parseMoney(payerBalance, allowNegative: true);
  final payeeCredit = parseMoney(payeeBalance, allowNegative: true);
  final debt = payerDebt < BigInt.zero ? -payerDebt : BigInt.zero;
  final credit = payeeCredit > BigInt.zero ? payeeCredit : BigInt.zero;
  return (debt < credit ? debt : credit).toString();
}
