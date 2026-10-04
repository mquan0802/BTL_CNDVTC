import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/network/dio_client.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

void main() {
  test('máy mất mạng: refresh tự động không gọi API nào, kể cả khi server chưa bị đánh dấu offline', () async {
    final api = FakeSyncApi();
    final groups = FakeGroupsService();
    final container = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(InMemoryLocalStore()),
      syncApiProvider.overrideWithValue(api),
      groupsServiceProvider.overrideWithValue(groups),
      deviceOnlineProvider.overrideWith(_DeviceOffline.new),
    ]);
    addTearDown(container.dispose);

    await container.read(groupSyncEngineProvider).refresh('g1', verify: true);
    await container.read(groupSyncEngineProvider).syncMyGroups();

    expect(api.calls, isEmpty);
    expect(groups.detailCalls, 0);
  });

  testWidgets('máy mất mạng: heartbeat không thăm dò máy chủ', (tester) async {
    final adapter = _CountingAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))..httpClientAdapter = adapter;
    final container = ProviderContainer(overrides: [
      dioProvider.overrideWithValue(dio),
      deviceOnlineProvider.overrideWith(_DeviceOffline.new),
      networkStatusProvider.overrideWith(_ServerOffline.new),
    ]);
    addTearDown(container.dispose);

    container.listen(connectionHeartbeatProvider, (_, __) {});
    await tester.pump(const Duration(seconds: 60));

    expect(adapter.paths, isEmpty);
  });
}

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

class _ServerOffline extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.offline;
}

class _CountingAdapter implements HttpClientAdapter {
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    paths.add(options.path);
    throw DioException.connectionError(requestOptions: options, reason: 'offline');
  }

  @override
  void close({bool force = false}) {}
}
