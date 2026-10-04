import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter({required this.fail});

  final bool fail;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (fail) throw DioException.connectionError(requestOptions: options, reason: 'offline');
    return ResponseBody.fromString('{}', 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('lỗi kết nối → offline; có response → online', () async {
    final reported = <NetworkStatus>[];
    Dio make({required bool fail}) => Dio()
      ..httpClientAdapter = _Adapter(fail: fail)
      ..interceptors.add(NetworkStatusInterceptor(reported.add));

    await expectLater(make(fail: true).get<dynamic>('http://x/'), throwsA(isA<DioException>()));
    await make(fail: false).get<dynamic>('http://x/');

    expect(reported, [NetworkStatus.offline, NetworkStatus.online]);
  });
}
