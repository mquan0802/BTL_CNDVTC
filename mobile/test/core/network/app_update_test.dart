import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/network/app_update.dart';

/// Máy chủ giả: build < 50 thì trả 426 như AppVersionMiddleware, ngược lại 200.
class _Adapter implements HttpClientAdapter {
  final sentBuilds = <Object?>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final build = options.headers['x-app-build'];
    sentBuilds.add(build);
    final old = build != null && int.parse(build as String) < 50;
    return ResponseBody.fromString(
      old ? '{"errorCode":"APP_UPDATE_REQUIRED","details":{"minBuild":50,"updateUrl":"https://tai.app"}}' : '{}',
      old ? 426 : 200,
      headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('gửi số build; máy chủ trả 426 thì báo cần cập nhật kèm link', () async {
    final adapter = _Adapter();
    final reported = <UpdateRequired>[];
    Dio make(String build) => Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(AppVersionInterceptor(reported.add, buildNumber: build));

    await make('50').get<dynamic>('http://x/');
    await make('').get<dynamic>('http://x/');
    expect(reported, isEmpty);

    await expectLater(make('49').get<dynamic>('http://x/'), throwsA(isA<DioException>()));
    expect(reported, [(updateUrl: 'https://tai.app')]);
    // Bản build tay (không có số build) không gửi header.
    expect(adapter.sentBuilds, ['50', null, '49']);
  });
}
