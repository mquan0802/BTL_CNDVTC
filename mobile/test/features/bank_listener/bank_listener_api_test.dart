import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/bank_listener/data/bank_listener_api.dart';

Dio _dio(void Function(RequestOptions o) check, Object data) => Dio(BaseOptions(baseUrl: 'http://test'))
  ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
    check(o);
    h.resolve(Response(requestOptions: o, statusCode: 200, data: {'data': data}));
  }));

void main() {
  test('register gửi label, trả deviceId và deviceSecret', () async {
    final api = BankListenerApi(
      dio: _dio((o) {
        expect(o.method, 'POST');
        expect(o.path, '/listener-devices');
        expect(o.data, {'label': 'Xiaomi Redmi Note 12'});
      }, {'deviceId': 'dev-1', 'deviceSecret': 'abc'}),
    );

    final device = await api.register('Xiaomi Redmi Note 12');

    expect(device.deviceId, 'dev-1');
    expect(device.deviceSecret, 'abc');
  });

  test('catalog đọc danh mục package kèm kênh', () async {
    final api = BankListenerApi(
      dio: _dio((o) => expect(o.path, '/bank-rules/packages'), [
        {'code': 'MB_PUSH', 'label': 'MB Bank', 'channel': 'PUSH', 'packageName': 'com.mbmobile'},
      ]),
    );

    final items = await api.catalog();

    expect(items.single.channel, 'PUSH');
    expect(items.single.packageName, 'com.mbmobile');
  });

  test('refCodePrefixes đọc danh sách tiền tố mã tham chiếu', () async {
    final api = BankListenerApi(
      dio: _dio((o) => expect(o.path, '/bank-rules/ref-code-prefixes'), {
        'prefixes': ['SPM', 'BTL'],
      }),
    );

    expect(await api.refCodePrefixes(), {'SPM', 'BTL'});
  });

  test('listDevices đọc lastUsedAt và revokedAt có thể null', () async {
    final api = BankListenerApi(
      dio: _dio((o) => expect(o.path, '/listener-devices'), [
        {'id': 'd1', 'label': 'Máy A', 'createdAt': '2026-10-28T01:00:00.000Z', 'lastUsedAt': null, 'revokedAt': null},
      ]),
    );

    final devices = await api.listDevices();

    expect(devices.single.label, 'Máy A');
    expect(devices.single.lastUsedAt, isNull);
  });
}
