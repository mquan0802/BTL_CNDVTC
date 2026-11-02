import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/admin/domain/amount_pattern.dart';

// Đúng cấu trúc thông báo MB Bank thật hứng ngày 01/11/2026; tên và số tài khoản đã thay bằng dữ liệu giả.
const _mbCredit = 'TK 03xxx111|GD: +2,000VND 01/11/26 11:02 |SD: 12,516VND|TU: NGUYEN VAN A - 0123456789|'
    'ND: BTL0BGEB3 i1CDCIEK/409861';
const _mbDebit = 'TK 03xxx111|GD: -2,000VND 01/11/26 11:05 |SD: 10,516VND|ND: BTL0BGEB3 chuyen tien';

void main() {
  test('mẫu MB tiền vào: ra đúng regex đang dùng, bắt số giao dịch chứ không bắt số dư', () {
    final pattern = suggestAmountPattern(_mbCredit, credit: true);

    expect(pattern, r'\+([\d.,]+)\s*VND');
    expect(RegExp(pattern!).firstMatch(_mbCredit)!.group(1), '2,000');
  });

  test('mẫu tiền ra: dấu trừ', () {
    final pattern = suggestAmountPattern(_mbDebit, credit: false);

    expect(pattern, r'-([\d.,]+)\s*VND');
    expect(RegExp(pattern!).firstMatch(_mbDebit)!.group(1), '2,000');
  });

  test('giữ đúng đơn vị tiền và khoảng trắng của ngân hàng', () {
    expect(suggestAmountPattern('So du thay doi +2.000đ luc 10:00 BTL7K3M4X', credit: true), r'\+([\d.,]+)\s*đ');
    expect(suggestAmountPattern('GD + 50,000 VNĐ ND BTL7K3M4X', credit: true), r'\+\s*([\d.,]+)\s*VNĐ');
  });

  test('không có số tiền mang dấu thì không đoán', () {
    expect(suggestAmountPattern('So tien: 2,000 VND ND BTL7K3M4X', credit: true), isNull);
  });

  test('tìm tiền vào trong mẫu chỉ có tiền ra thì không đoán (và ngược lại)', () {
    expect(suggestAmountPattern(_mbDebit, credit: true), isNull);
    expect(suggestAmountPattern(_mbCredit, credit: false), isNull);
  });

  test('số có dấu nhưng không kèm đơn vị tiền (số điện thoại +84…) không bị coi là số tiền', () {
    expect(suggestAmountPattern('Lien he +84 912345678 BTL7K3M4X', credit: true), isNull);
  });
}
