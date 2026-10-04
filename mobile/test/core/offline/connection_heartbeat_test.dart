import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/network/dio_client.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';

void main() {
  _providerTests();

  testWidgets('khi chưa có mạng: thăm dò máy chủ mỗi 20 giây, chưa có mạng thì không báo gì', (tester) async {
    var probes = 0;
    var reachable = 0;
    final hb = ConnectionHeartbeat(
      probe: () async {
        probes++;
        return false;
      },
      onReachable: () => reachable++,
    )..start();

    await tester.pump(const Duration(seconds: 60));
    hb.stop();

    expect(probes, 3);
    expect(reachable, 0);
  });

  testWidgets('thăm dò thành công: báo có mạng đúng một lần rồi dừng, không thăm dò thêm', (tester) async {
    var probes = 0;
    var reachable = 0;
    final hb = ConnectionHeartbeat(
      probe: () async {
        probes++;
        return probes >= 2;
      },
      onReachable: () => reachable++,
    )..start();

    await tester.pump(const Duration(seconds: 120));
    hb.stop();

    expect(probes, 2);
    expect(reachable, 1);
  });

  testWidgets('stop() hủy lịch thăm dò đang chờ', (tester) async {
    var probes = 0;
    final hb = ConnectionHeartbeat(
      probe: () async {
        probes++;
        return false;
      },
      onReachable: () {},
    )..start();

    hb.stop();
    await tester.pump(const Duration(seconds: 60));

    expect(probes, 0);
  });
}

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter({required this.reachableFromCall});

  final int reachableFromCall;
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    paths.add(options.path);
    if (paths.length < reachableFromCall) {
      throw DioException.connectionError(requestOptions: options, reason: 'offline');
    }
    return ResponseBody.fromString('{}', 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void _providerTests() {
  testWidgets('connectionHeartbeatProvider: offline thì thăm dò /health mỗi 20 giây, có mạng thì chuyển online', (tester) async {
    final adapter = _RecordingAdapter(reachableFromCall: 2);
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))..httpClientAdapter = adapter;
    final container = ProviderContainer(overrides: [
      dioProvider.overrideWithValue(dio),
      networkStatusProvider.overrideWith(_Offline.new),
    ]);
    addTearDown(container.dispose);

    // Provider autoDispose: trong app OfflineShell luôn watch nó; ở đây phải giữ một listener.
    container.listen(connectionHeartbeatProvider, (_, __) {});
    await tester.pump(const Duration(seconds: 60));

    expect(adapter.paths, everyElement('/health'));
    expect(adapter.paths.length, 2);
    expect(container.read(networkStatusProvider), NetworkStatus.online);
  });
}

class _Offline extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.offline;
}
