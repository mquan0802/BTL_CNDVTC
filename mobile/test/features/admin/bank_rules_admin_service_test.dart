import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/features/admin/data/bank_rules_admin_service.dart';

void main() {
  test('listAll đọc pendingFailures', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
        expect(o.path, '/admin/bank-rules');
        h.resolve(Response(requestOptions: o, statusCode: 200, data: {
          'data': [
            {
              'id': 'r1',
              'code': 'MB_PUSH',
              'label': 'MB Bank',
              'channel': 'PUSH',
              'packageName': 'com.mbmobile',
              'creditAmountPattern': r'\+([\d.,]+)\s*VND',
              'debitAmountPattern': null,
              'sampleText': 'GD: +2,000VND ND: BTL7K3M4X',
              'debitSampleText': null,
              'enabled': true,
              'pendingFailures': 3,
            },
          ],
        }));
      }));

    final rules = await BankRulesAdminService(dio: dio).listAll();

    expect(rules.single.pendingFailures, 3);
    expect(rules.single.debitAmountPattern, isNull);
  });

  test('bankRuleErrors lấy từng lỗi kiểm trong details.errors, không có thì lấy message', () {
    DioException err(Object? details) => DioException(
          requestOptions: RequestOptions(path: '/'),
          error: ApiException(
            statusCode: 400,
            errorCode: 'BANK_RULE_INVALID',
            message: 'Quy tắc ngân hàng không hợp lệ',
            details: details,
          ),
        );

    expect(bankRuleErrors(err({'errors': ['Lỗi A', 'Lỗi B']})), ['Lỗi A', 'Lỗi B']);
    expect(bankRuleErrors(err(null)), ['Quy tắc ngân hàng không hợp lệ']);
  });
}
