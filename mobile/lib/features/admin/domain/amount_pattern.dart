/// Đoán regex số tiền từ văn bản mẫu, để admin không phải tự viết regex (spec cổng lắng nghe Mục 2.1).
///
/// Tìm cụm "dấu + số + đơn vị tiền" (`+2,000VND`, `-2.000 đ`). Dấu là thứ tách số giao dịch khỏi số dư
/// (`SD: 12,516VND` không có dấu) và cũng là "dấu hiệu ghi có/ghi nợ" mà server đòi khi lưu. Thiếu đơn vị
/// tiền thì không đoán, để số điện thoại kiểu `+84…` không bị nhận là số tiền. Trả null khi không đoán
/// được — admin nhập regex tay.
///
/// ponytail: chỉ phủ ngân hàng ghi số tiền kèm dấu +/-. Ngân hàng ghi `So tien: 2,000 VND` thì rơi về
/// nhập tay; khi gặp thật thì cho admin chạm chọn số tiền trong văn bản.
String? suggestAmountPattern(String sample, {required bool credit}) {
  final sign = credit ? r'\+' : '-';
  final match = RegExp('$sign(\\s*)\\d[\\d.,]*(\\s*)(VNĐ|VND|đ)', caseSensitive: false).firstMatch(sample);
  if (match == null) return null;
  final gapAfterSign = match.group(1)!.isEmpty ? '' : r'\s*';
  final pattern = '$sign$gapAfterSign([\\d.,]+)\\s*${RegExp.escape(match.group(3)!)}';
  return RegExp(pattern).hasMatch(sample) ? pattern : null;
}
