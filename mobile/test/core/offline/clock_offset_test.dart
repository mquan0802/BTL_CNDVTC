import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/core/offline/sync/clock_offset.dart';

import '../../support/in_memory_local_store.dart';

void main() {
  final device = DateTime.utc(2026, 11, 11, 8);

  test('chưa gặp máy chủ lần nào → offset 0, now() là giờ máy', () {
    final clock = ClockOffset(deviceNow: () => device);
    expect(clock.offset, Duration.zero);
    expect(clock.now(), device);
  });

  test('observe giờ máy chủ → now() cộng đúng độ lệch', () {
    final clock = ClockOffset(deviceNow: () => device);
    clock.observe(device.add(const Duration(minutes: 3)));
    expect(clock.offset, const Duration(minutes: 3));
    expect(clock.now(), device.add(const Duration(minutes: 3)));
  });

  test('lệch dưới 1 giây so với giá trị đang có thì không ghi lại', () {
    final saved = <Duration>[];
    final clock = ClockOffset(deviceNow: () => device, onChanged: saved.add);
    clock.observe(device.add(const Duration(seconds: 10)));
    clock.observe(device.add(const Duration(seconds: 10, milliseconds: 400)));
    expect(saved, [const Duration(seconds: 10)]);
  });

  test('load đọc offset đã lưu; observe ghi lại vào kho', () async {
    final store = InMemoryLocalStore();
    await store.putAll(Boxes.syncMeta, {
      Boxes.clockKey: {'offsetMs': 5000},
    });
    final clock = await ClockOffset.load(store);
    expect(clock.offset, const Duration(seconds: 5));

    clock.observe(DateTime.now().toUtc().add(const Duration(minutes: 1)));
    await Future<void>.delayed(Duration.zero);
    final ms = (await store.get(Boxes.syncMeta, Boxes.clockKey))!['offsetMs'] as int;
    expect(ms, closeTo(60000, 1000));
  });

  test('interceptor đọc header Date của phản hồi; header hỏng thì bỏ qua', () {
    final clock = ClockOffset(deviceNow: () => device);
    final interceptor = ClockOffsetInterceptor(clock);
    Response<dynamic> response(String date) => Response<dynamic>(
          requestOptions: RequestOptions(path: '/'),
          headers: Headers.fromMap({
            'date': [date],
          }),
        );

    interceptor.onResponse(response('Wed, 11 Nov 2026 08:02:00 GMT'), ResponseInterceptorHandler());
    expect(clock.offset, const Duration(minutes: 2));

    interceptor.onResponse(response('không phải ngày'), ResponseInterceptorHandler());
    expect(clock.offset, const Duration(minutes: 2));
  });
}
