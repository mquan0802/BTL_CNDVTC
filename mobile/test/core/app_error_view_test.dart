import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/core/widgets/app_error_view.dart';

void main() {
  testWidgets('lỗi mất mạng (DioException) hiện thông báo tiếng Việt, không hiện chuỗi kỹ thuật', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AppErrorView(failure: _networkError()))));

    expect(find.textContaining('Không kết nối được máy chủ'), findsOneWidget);
    expect(find.textContaining('DioException'), findsNothing);
    expect(find.textContaining('ApiException'), findsNothing);
  });
}

/// Đúng như `_ErrorInterceptor` của app ném ra khi không kết nối được máy chủ.
DioException _networkError() => DioException(
      requestOptions: RequestOptions(path: '/'),
      type: DioExceptionType.connectionError,
      error: ApiException.network('Không kết nối được máy chủ, kiểm tra lại đường truyền'),
    );
