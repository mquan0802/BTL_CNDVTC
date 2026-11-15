import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/error/app_failure.dart';
import 'package:group_expense/core/network/api_exception.dart';

DioException _unauthorized(String path, String message) => DioException(
      requestOptions: RequestOptions(path: path),
      error: ApiException(statusCode: 401, errorCode: 'UNAUTHORIZED', message: message),
    );

void main() {
  test('sai mật khẩu (401 ở API đăng nhập) hiện câu của server, không phải "phiên hết hạn"', () {
    expect(
        userMessage(_unauthorized('/auth/demo', 'Email hoặc mật khẩu không đúng')), 'Email hoặc mật khẩu không đúng');
  });

  test('401 ở API thường vẫn là phiên đăng nhập hết hạn', () {
    expect(userMessage(_unauthorized('/groups', 'Unauthorized')), 'Phiên đăng nhập đã hết hạn');
  });
}
