import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/router/app_router.dart';
import 'package:group_expense/features/notifications/push/push_event_handler.dart';
import 'package:group_expense/features/notifications/push/push_messaging_client.dart';

import '../../support/notification_fakes.dart';

void main() {
  late FakeNotificationsApi api;
  late List<String> routes;
  late List<(PushMessage, String?)> banners;
  late int refreshes;
  late PushEventHandler handler;

  setUp(() {
    api = FakeNotificationsApi();
    routes = [];
    banners = [];
    refreshes = 0;
    handler = PushEventHandler(
      api: api,
      navigate: routes.add,
      showBanner: (message, route) => banners.add((message, route)),
      refresh: () => refreshes++,
    );
  });

  group('bấm vào thông báo trên khay hệ thống', () {
    test('đánh dấu đúng dòng đã đọc, cập nhật huy hiệu, mở nhóm', () async {
      await handler.handleOpened(const PushMessage(data: {'notificationId': 'n1', 'groupId': 'g1'}));

      expect(api.markedRead, ['n1']);
      expect(refreshes, 1);
      expect(routes, ['/groups/g1']);
    });

    test('không có màn đích (thông báo hệ thống) → mở hộp thư', () async {
      await handler.handleOpened(const PushMessage(data: {'notificationId': 'n1', 'type': 'SYSTEM_ANNOUNCEMENT'}));

      expect(routes, [AppRoute.notifications]);
    });

    test('lời mời kết bạn → mở tab Bạn bè để chấp nhận / từ chối', () async {
      await handler.handleOpened(const PushMessage(data: {'notificationId': 'n1', 'type': 'FRIEND_REQUEST'}));

      expect(routes, [AppRoute.friends]);
    });

    test('gói tin cũ không có notificationId → không đánh dấu, vẫn mở đúng màn', () async {
      await handler.handleOpened(const PushMessage(data: {'groupId': 'g1'}));

      expect(api.markedRead, isEmpty);
      expect(routes, ['/groups/g1']);
    });

    test('mạng chậm: mở màn ngay, không chờ đánh dấu đã đọc; huy hiệu làm mới sau khi đánh dấu xong', () async {
      final gate = Completer<void>();
      final slow = _SlowMarkReadApi(gate);
      final opened = PushEventHandler(
        api: slow,
        navigate: routes.add,
        showBanner: (_, __) {},
        refresh: () => refreshes++,
      ).handleOpened(const PushMessage(data: {'notificationId': 'n1', 'groupId': 'g1'}));
      await pumpEventQueue();

      expect(routes, ['/groups/g1']);
      expect(refreshes, 0);

      gate.complete();
      await opened;
      expect(slow.markedRead, ['n1']);
      expect(refreshes, 1);
    });

    test('đánh dấu đã đọc lỗi → không ném, vẫn mở màn', () async {
      api.failWith = Exception('mất mạng');

      await expectLater(
        handler.handleOpened(const PushMessage(data: {'notificationId': 'n1', 'groupId': 'g1'})),
        completes,
      );
      expect(routes, ['/groups/g1']);
    });
  });

  group('push tới khi app đang mở', () {
    test('hiện banner kèm màn đích, cập nhật huy hiệu, KHÔNG đánh dấu đã đọc', () {
      const message = PushMessage(
        title: 'Khoản chi mới',
        body: 'Ăn trưa',
        data: {'notificationId': 'n1', 'groupId': 'g1'},
      );

      handler.handleForeground(message);

      expect(banners.single.$1, same(message));
      expect(banners.single.$2, '/groups/g1');
      expect(refreshes, 1);
      expect(api.markedRead, isEmpty);
    });
  });
}

class _SlowMarkReadApi extends FakeNotificationsApi {
  _SlowMarkReadApi(this.gate);
  final Completer<void> gate;

  @override
  Future<void> markRead(String id) async {
    await gate.future;
    return super.markRead(id);
  }
}
