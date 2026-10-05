/// Mã lỗi server (G1-6 mục 4) sang thông báo tiếng Việt. Đặt một chỗ để mọi màn dùng chung.
String settlementErrorMessage(String? errorCode) => switch (errorCode) {
      'INVALID_TRANSITION' => 'Thanh toán này vừa được cập nhật bởi người khác. Dữ liệu đã được làm mới.',
      'PENDING_REQUEST_EXISTS' => 'Giữa hai người đã có yêu cầu đang chờ.',
      'AMOUNT_EXCEEDS_LIMIT' => 'Số tiền vượt mức cho phép. Dữ liệu đã được làm mới.',
      'INVALID_SETTLEMENT_AMOUNT' => 'Số tiền phải lớn hơn 0.',
      'INVALID_COUNTERPARTY' => 'Người nhận không hợp lệ.',
      _ => 'Không thực hiện được. Vui lòng thử lại.',
    };
