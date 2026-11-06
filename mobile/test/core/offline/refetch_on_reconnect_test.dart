import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/app_retry.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';

void main() {
  late ProviderContainer container;
  late int builds;
  late FutureProvider<int> probe;

  setUp(() {
    container = ProviderContainer(retry: noAutoRetry);
    builds = 0;
    probe = FutureProvider.autoDispose<int>((ref) async {
      ref.refetchOnReconnect();
      return ++builds;
    });
    container.listen(probe, (_, __) {});
  });

  tearDown(() => container.dispose());

  test('máy mất mạng rồi có mạng lại: tự tải lại', () async {
    await container.read(probe.future);

    container.read(deviceOnlineProvider.notifier).set(false);
    await container.read(probe.future);
    container.read(deviceOnlineProvider.notifier).set(true);
    await container.read(probe.future);

    expect(builds, 2);
  });

  test('máy vẫn có mạng nhưng máy chủ sống lại: cũng tự tải lại', () async {
    await container.read(probe.future);

    container.read(networkStatusProvider.notifier).set(NetworkStatus.offline);
    await container.read(probe.future);
    container.read(networkStatusProvider.notifier).set(NetworkStatus.online);
    await container.read(probe.future);

    expect(builds, 2);
  });

  test('vẫn có mạng suốt thì không tải lại', () async {
    await container.read(probe.future);
    container.read(networkStatusProvider.notifier).set(NetworkStatus.online);
    await container.read(probe.future);

    expect(builds, 1);
  });
}
