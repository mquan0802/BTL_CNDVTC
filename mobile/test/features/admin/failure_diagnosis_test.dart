import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/admin/data/bank_rules_admin_service.dart';
import 'package:group_expense/features/admin/domain/failure_diagnosis.dart';

// Đúng cấu trúc thông báo MB Bank thật; tên và số tài khoản đã thay bằng dữ liệu giả.
const _debit = 'TK 03xxx111|GD: -2,000VND 03/11/26 01:08 |SD: 12,516VND|DEN: NGUYEN VAN A - -0123456789|'
    'ND: BTLH8YWEA - Ma giao dich/ Trace 187351';
const _credit = 'TK 03xxx111|GD: +2,000VND 01/11/26 11:02 |SD: 12,516VND|TU: NGUYEN VAN A - 0123456789|'
    'ND: BTL0BGEB3 i1CDCIEK/409861';

BankRule _rule({String credit = r'\+([\d.,]+)\s*VND', String? debit, bool enabled = true}) => BankRule(
      id: 'r1',
      code: 'MB_PUSH',
      label: 'MB Bank',
      channel: 'PUSH',
      packageName: 'com.mbmobile',
      creditAmountPattern: credit,
      debitAmountPattern: debit,
      sampleText: _credit,
      debitSampleText: null,
      enabled: enabled,
      pendingFailures: 1,
    );

void main() {
  test('tiền ra mà quy tắc chưa có mẫu tiền ra: nói rõ, gợi ý dùng làm mẫu tiền ra', () {
    final d = diagnoseFailure(_debit, _rule());

    expect(d.message, contains('chưa có mẫu tiền ra'));
    expect(d.useAs, SampleKind.debit);
  });

  test('tiền ra có mẫu nhưng không khớp: có thể ngân hàng đổi định dạng', () {
    final d = diagnoseFailure(_debit, _rule(debit: r'-([\d.,]+)\s*VNĐ'));

    expect(d.message, contains('không khớp mẫu tiền ra'));
    expect(d.useAs, SampleKind.debit);
  });

  test('tiền vào không khớp mẫu tiền vào hiện tại', () {
    final d = diagnoseFailure(_credit, _rule(credit: r'\+([\d.,]+)\s*VNĐ'));

    expect(d.message, contains('không khớp mẫu tiền vào'));
    expect(d.useAs, SampleKind.credit);
  });

  test('quy tắc hiện tại đã đọc được (vừa sửa xong) thì nhắc Xử lý lại, không gợi ý mẫu', () {
    final d = diagnoseFailure(_debit, _rule(debit: r'-([\d.,]+)\s*VND'));

    expect(d.message, contains('Xử lý lại'));
    expect(d.useAs, isNull);
  });

  test('quy tắc đang tắt: máy chủ không đọc thông báo của gói này', () {
    final d = diagnoseFailure(_debit, _rule(enabled: false));

    expect(d.message, contains('đang tắt'));
  });

  test('không có số tiền mang dấu: phải nhập regex tay', () {
    final d = diagnoseFailure('So tien: 2,000 VND ND BTL7K3M4X', _rule());

    expect(d.message, contains('nhập regex tay'));
    expect(d.useAs, isNull);
  });

  test('nội dung đã bị xoá theo hạn lưu trữ: không đoán được', () {
    final d = diagnoseFailure(null, _rule());

    expect(d.message, contains('đã bị xoá'));
    expect(d.useAs, isNull);
  });

  test('regex hiện tại hỏng cú pháp không làm vỡ màn, coi như không khớp', () {
    final d = diagnoseFailure(_credit, _rule(credit: r'\+([\d.,]+'));

    expect(d.useAs, SampleKind.credit);
  });
}
