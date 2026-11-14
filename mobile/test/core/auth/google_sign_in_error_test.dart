import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/auth/auth_service.dart';

void main() {
  String msg(String code, [String? message]) =>
      googleSignInErrorMessage(PlatformException(code: code, message: message));

  test('mã 10 (SHA-1 chưa khai báo) chỉ đúng cách sửa và giữ mã gốc', () {
    final m = msg('sign_in_failed', 'com.google.android.gms.common.api.ApiException: 10: ');
    expect(m, contains('SHA-1'));
    expect(m, contains('sign_in_failed, mã 10'));
  });

  test('lỗi mạng của Google báo kiểm tra mạng', () {
    expect(msg('network_error', 'com.google.android.gms.common.api.ApiException: 7: '), contains('kiểm tra mạng'));
  });

  test('mã lạ vẫn hiện mã để tra cứu, không nuốt thành câu chung', () {
    expect(msg('sign_in_failed', 'com.google.android.gms.common.api.ApiException: 12500: '),
        'Đăng nhập Google thất bại (sign_in_failed, mã 12500).');
    expect(msg('exception', 'boom'), 'Đăng nhập Google thất bại (exception).');
  });
}
