/// Tài khoản nhận tiền (`GET/PUT /users/me/payout-account`) — dùng để sinh mã
/// VietQR khi thanh toán trong hệ thống. `bankCode` là chuỗi viết tắt ngắn
/// (ví dụ 'VCB'), khác với mã BIN dùng khi dựng chuỗi VietQR ở backend.
class PayoutAccount {
  const PayoutAccount({
    required this.bankCode,
    required this.accountNumber,
    required this.accountName,
  });

  final String bankCode;
  final String accountNumber;
  final String accountName;

  factory PayoutAccount.fromJson(Map<String, dynamic> json) => PayoutAccount(
        bankCode: json['bankCode'] as String,
        accountNumber: json['accountNumber'] as String,
        accountName: json['accountName'] as String,
      );

  Map<String, dynamic> toJson() => {'bankCode': bankCode, 'accountNumber': accountNumber, 'accountName': accountName};
}

/// Một dòng trong danh sách ngân hàng hỗ trợ VietQR (`GET /users/banks`).
class Bank {
  const Bank({required this.code, required this.name});

  final String code;
  final String name;

  factory Bank.fromJson(Map<String, dynamic> json) => Bank(
        code: json['code'] as String,
        name: json['name'] as String,
      );
}
