import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/sync/dead_letter_advice.dart';

void main() {
  test('403 và 404 chỉ còn Bỏ', () {
    expect(adviceFor(status: 403, code: 'FORBIDDEN').actions, [DeadLetterAction.discard]);
    expect(adviceFor(status: 403, code: 'FORBIDDEN').message, 'Bạn không còn là thành viên nhóm này');
    expect(adviceFor(status: 404, code: 'NOT_FOUND').message, 'Nhóm không còn tồn tại');
  });

  test('GROUP_ARCHIVED → Gửi lại hoặc Bỏ', () {
    final a = adviceFor(status: 400, code: 'GROUP_ARCHIVED');
    expect(a.message, 'Nhóm đã được lưu trữ trong lúc bạn ngoại tuyến');
    expect(a.actions, [DeadLetterAction.resend, DeadLetterAction.discard]);
  });

  test('người trả / phần chia không hợp lệ → Sửa và gửi lại', () {
    expect(adviceFor(status: 400, code: 'INVALID_PAID_BY').message, 'Người trả tiền đã rời nhóm');
    expect(adviceFor(status: 400, code: 'INVALID_SPLIT').actions.first, DeadLetterAction.editAndResend);
  });

  test('400 khác → nêu thông điệp máy chủ, Sửa và gửi lại', () {
    final a = adviceFor(status: 400, code: 'INVALID_AMOUNT', serverMessage: 'Số tiền khoản chi phải lớn hơn 0');
    expect(a.message, 'Dữ liệu không hợp lệ: Số tiền khoản chi phải lớn hơn 0');
    expect(a.actions, [DeadLetterAction.editAndResend, DeadLetterAction.discard]);
  });

  test('mã lạ → đủ ba hành động', () {
    final a = adviceFor(status: 409, code: 'IDEMPOTENCY_KEY_REUSED', serverMessage: 'Khóa đã dùng');
    expect(a.message, 'Khóa đã dùng');
    expect(a.actions, DeadLetterAction.values);
  });
}
