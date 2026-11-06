/// Chi tiết đầy đủ một thanh toán (`GET /settlements/:id`) — khác với
/// `CachedSettlement` (kho offline, chỉ 5 trường phục vụ danh sách), model này
/// lấy mới từ server mỗi lần mở màn chi tiết, không cache.
class SettlementDetail {
  const SettlementDetail({
    required this.id,
    required this.groupId,
    required this.payerMemberId,
    required this.payeeMemberId,
    required this.amount,
    required this.paymentMethod,
    required this.status,
    required this.createdByMemberId,
    required this.confirmedAt,
    required this.createdAt,
    this.actualAmount,
  });

  final String id;
  final String groupId;
  final String payerMemberId;
  final String payeeMemberId;
  final String amount;
  final String paymentMethod;
  final String status;
  final String createdByMemberId;
  final DateTime? confirmedAt;
  final DateTime createdAt;

  /// QĐ-G: số tiền thực nhận khi khác số yêu cầu (sự kiện tiền vào hoặc người nhận xác nhận). null = đúng `amount`.
  final String? actualAmount;

  factory SettlementDetail.fromJson(Map<String, dynamic> json) => SettlementDetail(
        id: json['id'] as String,
        groupId: json['groupId'] as String,
        payerMemberId: json['payerMemberId'] as String,
        payeeMemberId: json['payeeMemberId'] as String,
        amount: json['amount'] as String,
        paymentMethod: json['paymentMethod'] as String,
        status: json['status'] as String,
        createdByMemberId: json['createdByMemberId'] as String,
        confirmedAt: json['confirmedAt'] == null ? null : DateTime.parse(json['confirmedAt'] as String),
        createdAt: DateTime.parse(json['createdAt'] as String),
        actualAmount: json['actualAmount'] as String?,
      );
}

/// Mã QR của luồng "Thanh toán trong hệ thống" (`POST /settlements/:id/payment-intent`).
class PaymentIntent {
  const PaymentIntent({required this.refCode, required this.qrPayload, required this.expiresAt});

  final String refCode;
  final String qrPayload;
  final DateTime? expiresAt;

  factory PaymentIntent.fromJson(Map<String, dynamic> json) => PaymentIntent(
        refCode: json['refCode'] as String,
        qrPayload: json['qrPayload'] as String,
        expiresAt: json['expiresAt'] == null ? null : DateTime.parse(json['expiresAt'] as String),
      );
}
