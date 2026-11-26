import '../../../core/format/formatters.dart';
import '../../../core/money/money.dart';

/// 3 kiểu chia (Mục 6.4 đặc tả). `SHARE` ("Theo suất") đã bỏ cả hai phía; khoản/thao tác chờ
/// cũ còn trong máy kiểu SHARE được mở lại dưới dạng EXACT.
enum SplitMethod { equal, exact, percentage }

/// Dựng phần `split` của `CreateExpenseDto` — dùng để gửi lên backend.
/// Hàm thuần, không phụ thuộc widget, test độc lập được.
Map<String, dynamic> buildSplitPayload({
  required SplitMethod method,
  List<String> participants = const [],
  Map<String, String> amounts = const {},
  Map<String, double> percents = const {},
}) {
  switch (method) {
    case SplitMethod.equal:
      return {'kind': 'EQUAL', 'participants': participants};
    case SplitMethod.exact:
      return {'kind': 'EXACT', 'amounts': amounts};
    case SplitMethod.percentage:
      return {'kind': 'PERCENTAGE', 'percents': percents};
  }
}

/// Dựng `SplitInput` (kiểu của `computeShares` trong `core/money/money.dart`)
/// từ cùng một bộ giá trị UI đã nhập, để tính xem trước phần chia trên máy
/// trước khi gọi API — không cần gọi lại backend để biết trước kết quả.
SplitInput toSplitInput({
  required SplitMethod method,
  List<String> participants = const [],
  Map<String, String> amounts = const {},
  Map<String, double> percents = const {},
}) {
  switch (method) {
    case SplitMethod.equal:
      return EqualSplit(participants);
    case SplitMethod.exact:
      return ExactSplit(amounts);
    case SplitMethod.percentage:
      return PercentageSplit(percents);
  }
}

/// Chú thích "gồm N đ chênh lệch làm tròn" khi người trả tiền không nằm
/// trong danh sách chia (trả hộ) và người đầu tiên trong danh sách phải
/// gánh thêm phần dư — theo Mục 6.3 (bản cập nhật) của đặc tả gốc. Trả
/// null nếu không cần chú thích.
///
/// ponytail: chỉ xử lý kiểu EQUAL — đây là kiểu duy nhất có một mức "chia
/// đều lý thuyết" (total ~/ count) rõ ràng để so sánh mà không phải chép
/// lại toàn bộ thuật toán phân bổ của PERCENTAGE. Muốn mở rộng cho
/// kiểu đó thì tính thêm "phần lý tưởng chưa làm tròn" riêng cho từng
/// kiểu rồi so sánh tương tự.
String? roundingNoteFor({
  required SplitMethod method,
  required String payerId,
  required List<String> orderedParticipantIds,
  required Map<String, String> computedShares,
  required String totalAmount,
}) {
  if (method != SplitMethod.equal) return null;
  if (orderedParticipantIds.isEmpty || orderedParticipantIds.contains(payerId)) {
    return null;
  }

  final recipientId = orderedParticipantIds.first;
  final total = parseMoney(totalAmount);
  final idealShare = total ~/ BigInt.from(orderedParticipantIds.length);
  final actualShare = parseMoney(computedShares[recipientId] ?? '0');

  if (actualShare <= idealShare) return null;

  final diff = actualShare - idealShare;
  return 'gồm ${formatVndForDisplay(formatMoney(diff))} chênh lệch làm tròn';
}
