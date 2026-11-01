import '../data/bank_listener_bridge.dart';

// Câu chữ nhắc theo trạng thái THẬT của máy (spec Mục 9.5). Chỉ đổi lời — không bao giờ dùng để chặn
// tạo mã QR hay đổi hành vi nghiệp vụ ("nhắc, không chặn").

/// Dòng dưới nút "Tôi đã chuyển khoản" trên màn QR. `null` = không cần nhắc.
String? payerQrHint(ListenerStatus s) {
  if (!s.supported) return null;
  if (!s.active) return 'Chưa bật thông báo — bạn sẽ cần bấm xác nhận thủ công sau khi chuyển.';
  // Suy đoán hành vi, không phải sự thật: đúng cả khi đoán sai, và tự hết sau giao dịch đầu tiên nghe được.
  if (s.lastBankSeenAt == null) {
    return 'Máy này chưa từng nhận thông báo ngân hàng nào. Nếu bạn chuyển khoản bằng máy khác hoặc trên '
        'máy tính, hãy bấm Tôi đã chuyển khoản sau khi chuyển xong.';
  }
  return null;
}

/// Màn Số dư của người đang được nợ.
String? creditorHint(ListenerStatus s, {required bool owed}) =>
    s.supported && owed && !s.active ? 'Bật thông báo ngân hàng để tự động ghi nhận khi có người trả bạn' : null;

/// Spec Mục 9.1b: cùng trạng thái AWAITING_CONFIRMATION, câu chữ đổi theo thời gian trôi.
String paymentProgressLabel(Duration awaitingFor, String payeeName) => awaitingFor < const Duration(minutes: 2)
    ? 'Đã ghi nhận chuyển khoản · đang xử lý'
    : 'Đang chờ $payeeName xác nhận';

/// Phụ đề ô "Tự động ghi nhận thanh toán" ở màn Hồ sơ.
String listenerTileSubtitle(ListenerStatus? s) {
  if (s == null) return 'Nghe thông báo ngân hàng để tự xác nhận chuyển khoản';
  if (!s.supported) return 'Chỉ có trên Android';
  if (s.active) return 'Đang bật · ${s.channels.join(', ')}';
  if (s.registered && !s.needsReRegister && !s.linkedToMe) return 'Máy đang nghe cho tài khoản khác — bấm để gắn';
  return 'Chưa bật — bấm để bật';
}

/// Một dòng nhật ký: `outcome`/`errorCode` của server, hoặc `GAVE_UP` do máy tự đặt.
String listenerResultLabel(String result) => switch (result) {
      'COMPLETED' => 'Tiền đã về — thanh toán hoàn tất',
      'MARKED_PAID' => 'Đã ghi nhận chuyển khoản, chờ người nhận',
      'ALREADY_AWAITING' => 'Chuyển khoản đã được ghi nhận trước đó',
      'PAIRED_DEBIT_EVENT' => 'Khớp với thanh toán đã hoàn tất',
      'SETTLEMENT_ALREADY_FINAL' => 'Thanh toán đã kết thúc — xem cảnh báo trong chi tiết thanh toán',
      'UNKNOWN_REF_CODE' => 'Mã giao dịch không tồn tại',
      'NOT_OWNER' => 'Không phải thanh toán của bạn',
      'PARSE_FAILED' => 'Không đọc được thông báo này. Đã báo quản trị — bạn có thể xác nhận thủ công.',
      'STILL_RETRYING' => 'Chưa gửi được sau 10 lần thử — vẫn tự thử lại',
      // Nhật ký cũ trước Mục 12.5, khi hàng đợi còn bỏ cuộc sau 10 lần.
      'GAVE_UP' => 'Không gửi được lên máy chủ sau 10 lần thử',
      _ => result,
    };

/// Spec Mục 3.4 / QĐ-M: trên các ROM này, công tắc người dùng bật một lần là cách chữa duy nhất.
/// Tên mục cài đặt khác nhau theo phiên bản ROM nên chỉ chỉ hướng, kèm nút mở cài đặt ứng dụng.
String autostartGuide(String manufacturer) {
  final m = manufacturer.toLowerCase();
  if (const {'xiaomi', 'redmi', 'poco'}.contains(m)) {
    return 'Xiaomi: trong cài đặt ứng dụng, bật "Tự khởi động" và đặt tiết kiệm pin thành "Không hạn chế".';
  }
  if (const {'oppo', 'realme', 'oneplus'}.contains(m)) {
    return 'Oppo/Realme: trong cài đặt ứng dụng → Pin, bật "Cho phép hoạt động nền" và "Cho phép tự khởi động".';
  }
  if (m == 'vivo') {
    return 'Vivo: bật "Tự khởi động" cho ứng dụng và cho phép "Tiêu thụ điện nền cao".';
  }
  if (m == 'samsung') {
    return 'Samsung: trong cài đặt ứng dụng → Pin, chọn "Không giới hạn".';
  }
  return 'Nếu máy tự tắt ứng dụng chạy nền: vào cài đặt ứng dụng → Pin, cho phép chạy nền không hạn chế.';
}
