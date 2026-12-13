import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/notifications/data/notifications_api.dart';
import 'package:group_expense/features/notifications/domain/notification_models.dart';

/// Dio giả: [inspect] xem request, rồi trả [data] như backend thật (đã bọc `{ data: ... }`).
Dio _dio(void Function(RequestOptions o) inspect, {Object? data}) {
  return Dio(BaseOptions(baseUrl: 'http://test'))
    ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      inspect(o);
      h.resolve(Response(requestOptions: o, statusCode: 200, data: data));
    }));
}

void main() {
  group('NotificationsApi', () {
    test('list gửi limit + cursor và đọc items/nextCursor trong data', () async {
      late RequestOptions sent;
      final api = NotificationsApi(
        dio: _dio((o) => sent = o, data: {
          'data': {
            'items': [
              {
                'id': 'n1',
                'type': 'EXPENSE_CREATED',
                'title': 'Khoản chi mới',
                'body': 'Ăn trưa · 90.000đ',
                'data': {'groupId': 'g1', 'expenseId': 'e1'},
                'readAt': null,
                'createdAt': '2026-11-04T01:02:03.000Z',
              },
            ],
            'nextCursor': 'c2',
          },
        }),
      );

      final page = await api.list(cursor: 'c1');

      expect(sent.method, 'GET');
      expect(sent.path, '/notifications');
      expect(sent.queryParameters, {'limit': 20, 'cursor': 'c1'});
      expect(page.nextCursor, 'c2');
      expect(page.items.single.id, 'n1');
      expect(page.items.single.data, {'groupId': 'g1', 'expenseId': 'e1'});
      expect(page.items.single.isRead, isFalse);
      expect(page.items.single.createdAt, DateTime.utc(2026, 11, 4, 1, 2, 3));
    });

    test('list không có cursor thì không gửi khoá cursor', () async {
      late RequestOptions sent;
      final api = NotificationsApi(dio: _dio((o) => sent = o, data: {'data': {'items': [], 'nextCursor': null}}));

      await api.list();

      expect(sent.queryParameters.containsKey('cursor'), isFalse);
    });

    test('unreadCount đọc data.count', () async {
      final api = NotificationsApi(dio: _dio((_) {}, data: {'data': {'count': 3}}));

      expect(await api.unreadCount(), 3);
    });

    test('markRead và markAllRead gọi đúng đường dẫn POST', () async {
      final calls = <String>[];
      final api = NotificationsApi(dio: _dio((o) => calls.add('${o.method} ${o.path}')));

      await api.markRead('n1');
      await api.markAllRead();

      expect(calls, ['POST /notifications/n1/read', 'POST /notifications/read-all']);
    });

    test('getSettings đọc kênh và từng dòng kèm cờ mandatory', () async {
      final api = NotificationsApi(
        dio: _dio((_) {}, data: {
          'data': {
            'channels': [
              {'key': 'PUSH', 'label': 'Thông báo đẩy'},
            ],
            'items': [
              {'channelKey': 'PUSH', 'type': 'DEBT_REMINDER', 'enabled': true, 'mandatory': true},
              {'channelKey': 'PUSH', 'type': 'EXPENSE_CREATED', 'enabled': false, 'mandatory': false},
            ],
          },
        }),
      );

      final settings = await api.getSettings();

      expect(settings.channels.single.label, 'Thông báo đẩy');
      expect(settings.items.first.mandatory, isTrue);
      expect(settings.items.last.enabled, isFalse);
    });

    test('updateSetting gửi PUT với body { items: [một dòng] }', () async {
      late RequestOptions sent;
      final api = NotificationsApi(dio: _dio((o) => sent = o));

      await api.updateSetting(const NotificationSettingItem(
        channelKey: 'PUSH',
        type: 'EXPENSE_UPDATED',
        enabled: false,
        mandatory: false,
      ));

      expect(sent.method, 'PUT');
      expect(sent.path, '/notification-settings');
      expect(sent.data, {
        'items': [
          {'channelKey': 'PUSH', 'type': 'EXPENSE_UPDATED', 'enabled': false},
        ],
      });
    });

    test('đăng ký token gửi token + platform; huỷ đăng ký mã hoá token trong đường dẫn', () async {
      final sent = <RequestOptions>[];
      final api = NotificationsApi(dio: _dio(sent.add));

      await api.registerDeviceToken(token: 'abc:def/ghi', platform: 'android');
      await api.unregisterDeviceToken('abc:def/ghi');

      expect(sent[0].method, 'POST');
      expect(sent[0].path, '/device-tokens');
      expect(sent[0].data, {'token': 'abc:def/ghi', 'platform': 'android'});
      expect(sent[1].method, 'DELETE');
      expect(sent[1].path, '/device-tokens/abc%3Adef%2Fghi');
    });
  });

  group('mô hình', () {
    test('AppNotification.fromJson ép mọi giá trị data thành chuỗi', () {
      final n = AppNotification.fromJson({
        'id': 'n1',
        'type': 'SYSTEM_ANNOUNCEMENT',
        'title': 't',
        'body': 'b',
        'data': {'count': 3},
        'readAt': '2026-11-04T00:00:00.000Z',
        'createdAt': '2026-11-04T00:00:00.000Z',
      });

      expect(n.data, {'count': '3'});
      expect(n.isRead, isTrue);
    });

    test('markedRead giữ mốc đọc cũ nếu đã đọc', () {
      final first = DateTime(2026, 1, 1);
      final n = AppNotification(
        id: 'n1',
        type: 'X',
        title: 't',
        body: 'b',
        data: const {},
        readAt: first,
        createdAt: first,
      );

      expect(n.markedRead(DateTime(2027)).readAt, first);
    });

    test('routeForNotification: có groupId thì mở nhóm, không có thì null', () {
      expect(routeForNotification({'groupId': 'g1'}), '/groups/g1');
      expect(routeForNotification({'type': 'CREDIT_SHARE_REQUESTED', 'consentId': 'c1'}), '/credit-sharing');
      // Thông báo khoản chi (vd. "Có người ghi bạn đã trả") mở thẳng chi tiết khoản đó.
      expect(routeForNotification({'groupId': 'g1', 'expenseId': 'e1'}), '/groups/g1?expenseId=e1');
      expect(routeForNotification({'groupId': ''}), isNull);
      expect(routeForNotification({'senderId': 'u1'}), isNull);
      expect(routeForNotification({'type': 'FRIEND_REQUEST', 'senderId': 'u1'}), '/friends');
      expect(routeForNotification({'type': 'DEBT_REMINDER', 'friendId': 'u1'}), '/friends');
    });

    test('routeForNotification: thông báo trong nhóm mở thẳng màn chi tiết của nó (đúng data backend gửi)', () {
      for (final type in ['SETTLEMENT_AWAITING_CONFIRMATION', 'SETTLEMENT_CONFIRMED', 'SETTLEMENT_REJECTED']) {
        expect(routeForNotification({'type': type, 'groupId': 'g1', 'settlementId': 's1'}),
            '/groups/g1?open=settlement&id=s1');
      }
      expect(routeForNotification({'type': 'DEBT_REMINDER', 'groupId': 'g1'}), '/groups/g1?open=settlement-plan');
      expect(routeForNotification({'type': 'GROUP_JOIN_REQUEST', 'groupId': 'g1', 'requesterId': 'u1'}),
          '/groups/g1?open=join-requests');
      expect(routeForNotification({'type': 'RECURRING_EXPENSE_DUE', 'groupId': 'g1', 'recurringRunId': 'r1'}),
          '/groups/g1?open=recurring-run&id=r1');
      expect(routeForNotification({'type': 'RECURRING_RULE_PAUSED', 'groupId': 'g1', 'recurringRuleId': 'p1'}),
          '/groups/g1?open=recurring-rules');
      expect(routeForNotification({'type': 'GROUP_MEMBER_ADDED', 'groupId': 'g1'}), '/groups/g1');
    });

    test('nhãn loại: đủ 12 loại của backend; loại lạ thì hiện nguyên mã', () {
      const backendTypes = [
        'DEBT_REMINDER',
        'SETTLEMENT_AWAITING_CONFIRMATION',
        'SETTLEMENT_CONFIRMED',
        'SETTLEMENT_REJECTED',
        'FRIEND_REQUEST',
        'GROUP_MEMBER_ADDED',
        'GROUP_JOIN_REQUEST',
        'EXPENSE_CREATED',
        'EXPENSE_PAID_BY_YOU',
        'EXPENSE_UPDATED',
        'RECURRING_EXPENSE_DUE',
        'RECURRING_RULE_PAUSED',
        'SYSTEM_ANNOUNCEMENT',
      ];
      for (final type in backendTypes) {
        expect(notificationTypeLabel(type), isNot(type), reason: 'thiếu nhãn cho $type');
      }
      expect(notificationTypeLabel('LOAI_MOI'), 'LOAI_MOI');
    });

    test('NotificationSettings.replacing chỉ thay đúng dòng (kênh, loại)', () {
      const a = NotificationSettingItem(channelKey: 'PUSH', type: 'A', enabled: true, mandatory: false);
      const b = NotificationSettingItem(channelKey: 'PUSH', type: 'B', enabled: true, mandatory: false);
      const settings = NotificationSettings(channels: [], items: [a, b]);

      final next = settings.replacing(b.withEnabled(false));

      expect(next.items.map((i) => i.enabled), [true, false]);
    });
  });
}
