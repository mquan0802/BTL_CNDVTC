/// Mã lỗi server (G1-6 mục 4) sang thông báo tiếng Việt. Đặt một chỗ để mọi màn dùng chung.
String settlementErrorMessage(String? errorCode) => switch (errorCode) {
      'INVALID_TRANSITION' => 'Thanh toán này vừa được cập nhật bởi người khác. Dữ liệu đã được làm mới.',
      'PENDING_REQUEST_EXISTS' => 'Giữa hai người đã có yêu cầu đang chờ. Mỗi cặp chỉ được 1 thanh toán đang chờ.',
      'AMOUNT_EXCEEDS_LIMIT' => 'Số tiền vượt mức cho phép. Dữ liệu đã được làm mới.',
      'INVALID_SETTLEMENT_AMOUNT' => 'Số tiền phải lớn hơn 0.',
      'INVALID_COUNTERPARTY' => 'Người nhận không hợp lệ.',
      // Mã QR "Thanh toán trong hệ thống" (POST /settlements/:id/payment-intent)
      'NOT_PAYER' => 'Chỉ người trả mới tạo được mã QR cho thanh toán này.',
      'INVALID_SETTLEMENT_STATE' => 'Thanh toán không còn ở trạng thái chờ chuyển tiền. Dữ liệu đã được làm mới.',
      'PAYEE_PAYOUT_ACCOUNT_MISSING' => 'Người nhận chưa thiết lập tài khoản nhận tiền trong Hồ sơ.',
      'UNSUPPORTED_BANK' => 'Ngân hàng của người nhận chưa được hỗ trợ tạo mã QR.',
      _ => 'Không thực hiện được. Vui lòng thử lại.',
    };
