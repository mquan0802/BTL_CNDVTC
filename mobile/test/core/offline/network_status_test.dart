import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  test('connectivityStateProvider: phân biệt máy mất mạng với máy chủ không với tới được', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(connectivityStateProvider), ConnectivityState.online);

    container.read(networkStatusProvider.notifier).set(NetworkStatus.offline);
    expect(container.read(connectivityStateProvider), ConnectivityState.serverDown);

    container.read(deviceOnlineProvider.notifier).set(false);
    expect(container.read(connectivityStateProvider), ConnectivityState.deviceOffline);

    // Máy có mạng lại nhưng máy chủ vẫn chưa phản hồi: vẫn là serverDown, không phải online.
    container.read(deviceOnlineProvider.notifier).set(true);
    expect(container.read(connectivityStateProvider), ConnectivityState.serverDown);
  });
}
