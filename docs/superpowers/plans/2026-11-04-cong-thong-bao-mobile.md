# Cổng thông báo (Mobile) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans để thực hiện plan này từng task một, trong chính phiên làm việc hiện tại (chỉ dẫn cố định của người dùng — **không** chuyển sang subagent-driven). Các bước dùng checkbox (`- [ ]`) để theo dõi.

**Goal:** Đưa cổng thông báo backend (G3-3a–d, đã xong trên nhánh `G3-3-cong-thong-bao`) lên app Flutter: nhận push FCM, chuông có huy hiệu chưa đọc, hộp thư, màn cài đặt bật/tắt theo loại, và form broadcast cho admin.

**Architecture:** Một feature mới `lib/features/notifications/` gồm: `NotificationsApi` (gọi API Mục 9 của spec), lớp mỏng `PushMessagingClient` bọc `firebase_messaging` để test được bằng bản giả, `PushRegistrar` lo vòng đời token (đăng ký khi có phiên, huỷ khi đăng xuất), `PushEventHandler` xử lý push tới lúc app đang mở và lúc người dùng bấm vào thông báo. Màn hình dùng Riverpod 3 `AsyncNotifier` + cập nhật lạc quan, bám khuôn sẵn có của repo.

**Tech Stack:** Flutter (Dart ≥3.3), `flutter_riverpod` 3.4, `go_router` 18, `dio` 5, `firebase_core` 3 (có sẵn), `firebase_messaging` (mới), `flutter_test`.

**Spec:** [`docs/superpowers/specs/2026-10-23-cong-thong-bao-design.md`](../specs/2026-10-23-cong-thong-bao-design.md) — Mục 9 (API), Mục 12 (mobile). Plan backend đi kèm: [`2026-10-23-cong-thong-bao-backend.md`](2026-10-23-cong-thong-bao-backend.md).

## Ghi chú thực hiện (2026-11-04) — những chỗ bản thực tế lệch plan

| Chỗ | Plan viết | Thực tế | Cách xử lý |
|---|---|---|---|
| Task 1 | Chỉ thêm `notificationId` | Chạy test lộ ra **lỗi lệch đồng hồ** trong dispatcher: nó so `expires_at` (đồng hồ Postgres) với `Date.now()` (đồng hồ server ứng dụng). Đo được Neon nhanh hơn máy dev 2,2 giây → dòng đã hết hạn vẫn bị gửi | Câu nhận việc trả thẳng `expired` và `ttl_ms` tính bằng `now()` của Postgres; spec Mục 5.3 ghi thêm lý do |
| Task 3 bước 1 | Tìm manifest plugin trong `$LOCALAPPDATA/Pub/Cache` | Pub cache của máy này ở `E:/pub-cache` nên lệnh tìm ra rỗng | Lấy đường dẫn gói từ `.dart_tool/package_config.json`: plugin **có** khai `POST_NOTIFICATIONS`, không cần sửa manifest |
| Task 7 | Không nhắc | Test có sẵn `toggles dark mode switch when tapped` đếm 2 công tắc trên màn Hồ sơ | Sửa thành 1 (công tắc "Thông báo" đã được thay đúng như người dùng chốt) |
| Task 8 | "Test cũ vẫn qua vì thẻ mới giữ tiêu đề" | Test cũ còn kiểm dòng "Đang trong quá trình phát triển" | Đổi thành `findsNothing` — dòng đó biến mất là đúng ý định |

## Phạm vi và các quyết định đã chốt

Người dùng chốt ngày 2026-11-04:

| Chỗ | Chốt |
|---|---|
| Hộp thư ở đâu | Chuông trang trí sẵn ở Home thành nút bấm có huy hiệu, mở **màn riêng** `/notifications` (có nút quay lại). Tab "Hoạt động" giữ nguyên chỗ trống |
| Công tắc "Thông báo" cũ trong Hồ sơ | Chỉ lưu cục bộ, không điều khiển gì → **thay** bằng dòng mở màn cài đặt mới; **xoá** trường `notificationsEnabled` của `UserProfile` |
| Màn quản trị | Chỉ thay thẻ "Đẩy thông báo — đang phát triển" bằng **form broadcast**. Không làm quản lý kênh (chỉ có PUSH, backend từ chối kênh chưa có adapter) |

Quyết định mặc định của plan (mobile chưa có màn đích tương ứng):

| Thông báo mang | Bấm vào thì |
|---|---|
| `groupId` (khoản chi, thanh toán, được thêm vào nhóm) | Mở `/groups/:groupId` |
| Không có `groupId` (lời mời kết bạn, thông báo hệ thống) | Chỉ đánh dấu đã đọc. Mở từ khay hệ thống thì vào hộp thư |

Lý do: chưa có màn lời mời kết bạn nào ở mobile; `SettlementDetailScreen` đòi cả đối tượng `group` chứ không nhận id nên không mở thẳng được từ một id.

**Ngoài phạm vi:** iOS (cần APNs key — QĐ-12 spec); web và desktop (`firebase_messaging` trên web cần service worker); nút "Nhắc nợ" trong màn nhóm (backend chưa có endpoint).

**Có một task backend (Task 1):** gói tin FCM hiện chỉ mang `data` của thông báo (`type`, `groupId`…) mà **không mang id của dòng hộp thư**, nên app không biết đánh dấu dòng nào khi người dùng bấm vào thông báo hệ thống — trong khi spec yêu cầu bấm vào là đã đọc.

## Global Constraints

- **Đọc phản hồi từ `response.data['data']`.** Mọi phản hồi backend bọc trong `{ statusCode, data, path, timestamp }` (`TransformInterceptor`).
- **Push không bao giờ làm hỏng đăng nhập/đăng xuất.** Mọi lỗi của `PushRegistrar` và `PushEventHandler` bị bắt và ghi bằng `AppLogger.error(message, context:, error:, stackTrace:)` — giống nguyên tắc backend (QĐ-14).
- **Huỷ đăng ký token TRƯỚC khi xoá JWT.** `DELETE /device-tokens/:token` cần phiên còn sống; `AuthService.signOut()` xoá token cục bộ ở cuối.
- **Chỉ đánh dấu đã đọc khi người dùng chủ động bấm** (một thông báo trong hộp thư, nút "Đọc tất cả", hoặc thông báo trên khay hệ thống). Push tới lúc đang mở app **không** đánh dấu đã đọc.
- **Chỉ nghe sự kiện push khi đã đăng nhập.** `test/widget_test.dart` dựng cả `GroupExpenseApp` khi chưa đăng nhập; chạm Firebase lúc đó là vỡ test.
- **Chỉ đăng ký push trên Android và iOS.** Web/desktop: `pushPlatformProvider` trả `null` → không làm gì.
- **Không thêm `flutter_local_notifications`** (spec Mục 12): app đang mở thì hiện `SnackBar`; app nền/tắt thì FCM tự hiện vì backend gửi kèm `notification`.
- **Thao tác ghi bị khoá khi mất mạng** — dùng `ref.watch(connectivityStateProvider) != ConnectivityState.online` như `AdminScreen`.
- **Chạy test tuần tự:** `flutter test -j 1` (chạy song song treo vô hạn — lỗi có sẵn của repo).
- Chú thích và chuỗi giao diện bằng **tiếng Việt có dấu đầy đủ**. Theo `flutter_lints`; `flutter analyze` phải sạch.
- **Không `git commit` khi chưa được người dùng đồng ý.** Mỗi task kết thúc bằng checkpoint ghi sẵn lệnh commit.

---

## File Structure

```
backend/src/modules/notifications/notification-dispatcher.service.ts   # SỬA (Task 1): gắn notificationId vào data push

mobile/lib/features/notifications/
├── domain/notification_models.dart        # AppNotification, NotificationPage, NotificationSettings…, nhãn loại, routeForNotification
├── data/notifications_api.dart            # NotificationsApi + notificationsApiProvider
├── push/
│   ├── push_messaging_client.dart         # interface PushMessagingClient + PushMessage
│   ├── firebase_push_messaging_client.dart# bản thật, bọc firebase_messaging
│   ├── push_registrar.dart                # vòng đời token + pushRegistrarProvider + pushPlatformProvider
│   ├── push_event_handler.dart            # xử lý push tới / bấm vào thông báo (thuần, test được)
│   └── push_events_provider.dart          # nối luồng Firebase vào handler + scaffoldMessengerKeyProvider
└── presentation/
    ├── unread_count_provider.dart
    ├── notification_bell.dart             # chuông + huy hiệu trên Home
    ├── notification_inbox_notifier.dart
    ├── notifications_screen.dart          # /notifications
    └── notification_settings_screen.dart  # /notification-settings (kèm notifier)

mobile/test/support/notification_fakes.dart # FakeNotificationsApi, FakePushClient, notification(...)
mobile/test/features/notifications/*_test.dart
```

Sửa file có sẵn: `mobile/pubspec.yaml`, `mobile/lib/main.dart`, `mobile/lib/core/router/app_router.dart`, `mobile/lib/features/home/presentation/home_screen.dart`, `mobile/lib/features/profile/presentation/profile_screen.dart`, `mobile/lib/features/profile/presentation/user_profile_notifier.dart`, `mobile/lib/features/profile/domain/user_profile.dart`, `mobile/lib/features/admin/presentation/admin_screen.dart`, cùng các test tương ứng.

---

### Task 1: Backend — gắn `notificationId` vào gói tin push

**Files:**
- Modify: `backend/src/modules/notifications/notification-dispatcher.service.ts`
- Modify: `backend/src/modules/notifications/notification-dispatcher.integration.spec.ts`
- Modify: `docs/superpowers/specs/2026-10-23-cong-thong-bao-design.md` (dòng mô tả cột `data`)

**Interfaces:**
- Produces: mọi tin FCM có `data.notificationId = <id dòng notifications>` — Task 6 (mobile) đọc trường này.

- [ ] **Step 1: Sửa test cho đòi `notificationId`**

Trong `notification-dispatcher.integration.spec.ts`, test `'gửi thành công → SENT, có sent_at, attempts = 1'`, đổi:

```ts
    const { deliveryId } = await seedDelivery(ds, { userId });
```

thành:

```ts
    const { deliveryId, notificationId } = await seedDelivery(ds, { userId });
```

và trong khối `expect(adapter.calls[0][0]).toMatchObject({ ... })` của **chính test đó**, đổi `data: { groupId: 'g1' },` thành:

```ts
      // notificationId: app cần nó để đánh dấu đúng dòng đã đọc khi người dùng bấm vào thông báo hệ thống
      data: { groupId: 'g1', notificationId },
```

- [ ] **Step 2: Chạy, xác nhận thất bại**

Run: `cd backend && npm run test:integration -- notification-dispatcher`
Expected: FAIL đúng 1 test — `data` thiếu `notificationId`.

- [ ] **Step 3: Sửa dispatcher**

Trong `notification-dispatcher.service.ts`:

1. Trong `CLAIM_SQL`, đổi dòng `SELECT c.id, c.channel_key, ...` thành:

```sql
  SELECT c.id, c.notification_id, c.channel_key, c.attempts, n.user_id, n.title, n.body, n.data, n.expires_at, n.read_at
```

2. Trong `interface ClaimedRow`, thêm ngay dưới `id: string;`:

```ts
  notification_id: string;
```

3. Trong `sendGroup`, đổi `data: row.data,` thành:

```ts
      // Gói tin mang id dòng hộp thư để app đánh dấu ĐÚNG dòng đó đã đọc khi người dùng bấm vào thông báo.
      data: { ...row.data, notificationId: row.notification_id },
```

- [ ] **Step 4: Chạy lại, xác nhận qua; chạy prettier/eslint đúng file**

```bash
cd backend && npm run test:integration -- notification-dispatcher
npx prettier --check src/modules/notifications/notification-dispatcher.service.ts src/modules/notifications/notification-dispatcher.integration.spec.ts
npx eslint src/modules/notifications/notification-dispatcher.service.ts src/modules/notifications/notification-dispatcher.integration.spec.ts
```

Expected: 17/17 PASS; Prettier "All matched files use Prettier code style"; ESLint không in gì.

- [ ] **Step 5: Ghi vào spec**

Trong `docs/superpowers/specs/2026-10-23-cong-thong-bao-design.md`, đổi dòng:

```markdown
| `data` | `jsonb` | tham số deep link: `groupId`, `settlementId`, `expenseId`… |
```

thành:

```markdown
| `data` | `jsonb` | tham số deep link: `groupId`, `settlementId`, `expenseId`…. Gói tin FCM mang thêm `notificationId` (id của chính dòng này) để app đánh dấu đúng dòng đã đọc khi người dùng bấm vào thông báo trên khay hệ thống |
```

- [ ] **Step 6: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add backend/src/modules/notifications/notification-dispatcher.service.ts backend/src/modules/notifications/notification-dispatcher.integration.spec.ts docs/superpowers/specs/2026-10-23-cong-thong-bao-design.md
git commit -m "feat(notifications): gắn notificationId vào gói tin push để app đánh dấu đã đọc"
```

---

### Task 2: Mô hình dữ liệu và `NotificationsApi`

**Files:**
- Create: `mobile/lib/features/notifications/domain/notification_models.dart`
- Create: `mobile/lib/features/notifications/data/notifications_api.dart`
- Test: `mobile/test/features/notifications/notifications_api_test.dart`

**Interfaces:**
- Produces:
  - `class AppNotification { id, type, title, body, Map<String,String> data, DateTime? readAt, DateTime createdAt; bool get isRead; AppNotification markedRead(DateTime at); factory fromJson }`
  - `class NotificationPage { List<AppNotification> items; String? nextCursor }`
  - `class NotificationChannelInfo { key, label }`
  - `class NotificationSettingItem { channelKey, type, bool enabled, bool mandatory; withEnabled(bool) }`
  - `class NotificationSettings { channels, items; NotificationSettings replacing(NotificationSettingItem) }`
  - `class BroadcastResult { int inbox; int push }`
  - `String notificationTypeLabel(String type)`, `String? routeForNotification(Map<String, String> data)`
  - `class NotificationsApi` — `list({String? cursor, int limit})`, `unreadCount()`, `markRead(id)`, `markAllRead()`, `getSettings()`, `updateSetting(item)`, `registerDeviceToken({token, platform})`, `unregisterDeviceToken(token)`, `broadcast({title, body})`
  - `final notificationsApiProvider = Provider<NotificationsApi>`

- [ ] **Step 1: Viết test (sẽ thất bại)**

Tạo `mobile/test/features/notifications/notifications_api_test.dart`:

```dart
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

    test('broadcast gửi title/body và đọc số người nhận thật', () async {
      late RequestOptions sent;
      final api = NotificationsApi(dio: _dio((o) => sent = o, data: {'data': {'inbox': 120, 'push': 80}}));

      final result = await api.broadcast(title: 'Bảo trì', body: 'Tối nay 2h');

      expect(sent.path, '/admin/notifications/broadcast');
      expect(sent.data, {'title': 'Bảo trì', 'body': 'Tối nay 2h'});
      expect(result.inbox, 120);
      expect(result.push, 80);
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
      expect(routeForNotification({'groupId': ''}), isNull);
      expect(routeForNotification({'senderId': 'u1'}), isNull);
    });

    test('nhãn loại: đủ 11 loại của backend; loại lạ thì hiện nguyên mã', () {
      const backendTypes = [
        'DEBT_REMINDER',
        'SETTLEMENT_AWAITING_CONFIRMATION',
        'SETTLEMENT_CONFIRMED',
        'SETTLEMENT_REJECTED',
        'FRIEND_REQUEST',
        'GROUP_MEMBER_ADDED',
        'EXPENSE_CREATED',
        'EXPENSE_PAID_BY_YOU',
        'EXPENSE_UPDATED',
        'RECURRING_EXPENSE_DUE',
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
```

- [ ] **Step 2: Chạy, xác nhận thất bại**

Run: `cd mobile && flutter test -j 1 test/features/notifications/notifications_api_test.dart`
Expected: FAIL — không tìm thấy `package:group_expense/features/notifications/...`.

- [ ] **Step 3: Mô hình**

Tạo `mobile/lib/features/notifications/domain/notification_models.dart`:

```dart
import '../../../core/router/app_router.dart';

/// Một dòng trong hộp thư (spec cổng thông báo, Mục 6.4 — bảng `notifications`).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.data,
    required this.readAt,
    required this.createdAt,
  });

  final String id;
  final String type;
  final String title;
  final String body;

  /// Tham số deep link (`groupId`, `settlementId`, `expenseId`…). Luôn là chuỗi.
  final Map<String, String> data;
  final DateTime? readAt;
  final DateTime createdAt;

  bool get isRead => readAt != null;

  /// Bản đã đọc. Đã đọc từ trước thì giữ nguyên mốc cũ.
  AppNotification markedRead(DateTime at) => AppNotification(
        id: id,
        type: type,
        title: title,
        body: body,
        data: data,
        readAt: readAt ?? at,
        createdAt: createdAt,
      );

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final readAt = json['readAt'] as String?;
    return AppNotification(
      id: json['id'] as String,
      type: json['type'] as String,
      title: json['title'] as String,
      body: json['body'] as String,
      data: rawData.map((key, value) => MapEntry(key, '$value')),
      readAt: readAt == null ? null : DateTime.parse(readAt),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

class NotificationPage {
  const NotificationPage({required this.items, required this.nextCursor});

  final List<AppNotification> items;
  final String? nextCursor;
}

class NotificationChannelInfo {
  const NotificationChannelInfo({required this.key, required this.label});

  final String key;
  final String label;
}

/// Một công tắc (kênh, loại). `mandatory` = không tắt được (DEBT_REMINDER).
class NotificationSettingItem {
  const NotificationSettingItem({
    required this.channelKey,
    required this.type,
    required this.enabled,
    required this.mandatory,
  });

  final String channelKey;
  final String type;
  final bool enabled;
  final bool mandatory;

  NotificationSettingItem withEnabled(bool value) =>
      NotificationSettingItem(channelKey: channelKey, type: type, enabled: value, mandatory: mandatory);

  factory NotificationSettingItem.fromJson(Map<String, dynamic> json) => NotificationSettingItem(
        channelKey: json['channelKey'] as String,
        type: json['type'] as String,
        enabled: json['enabled'] as bool,
        mandatory: json['mandatory'] as bool? ?? false,
      );
}

class NotificationSettings {
  const NotificationSettings({required this.channels, required this.items});

  final List<NotificationChannelInfo> channels;
  final List<NotificationSettingItem> items;

  /// Bản mới với [item] thay cho dòng cùng (kênh, loại).
  NotificationSettings replacing(NotificationSettingItem item) => NotificationSettings(
        channels: channels,
        items: [
          for (final i in items)
            if (i.channelKey == item.channelKey && i.type == item.type) item else i,
        ],
      );

  factory NotificationSettings.fromJson(Map<String, dynamic> json) => NotificationSettings(
        channels: (json['channels'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map((c) => NotificationChannelInfo(key: c['key'] as String, label: c['label'] as String))
            .toList(),
        items: (json['items'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(NotificationSettingItem.fromJson)
            .toList(),
      );
}

class BroadcastResult {
  const BroadcastResult({required this.inbox, required this.push});

  /// Số người dùng có tin trong hộp thư (số THẬT, không phải số dự kiến).
  final int inbox;

  /// Số người sẽ nhận push (đã trừ người tắt thông báo hệ thống).
  final int push;
}

/// Nhãn tiếng Việt cho từng loại — khớp danh mục ở backend `notification-type.constant.ts` (11 loại).
const notificationTypeLabels = <String, String>{
  'DEBT_REMINDER': 'Nhắc nợ',
  'SETTLEMENT_AWAITING_CONFIRMATION': 'Có người báo đã chuyển tiền cho bạn',
  'SETTLEMENT_CONFIRMED': 'Thanh toán được xác nhận',
  'SETTLEMENT_REJECTED': 'Thanh toán bị từ chối',
  'FRIEND_REQUEST': 'Lời mời kết bạn',
  'GROUP_MEMBER_ADDED': 'Được thêm vào nhóm',
  'EXPENSE_CREATED': 'Khoản chi mới',
  'EXPENSE_PAID_BY_YOU': 'Có người ghi bạn đã trả tiền',
  'EXPENSE_UPDATED': 'Khoản chi được sửa',
  'RECURRING_EXPENSE_DUE': 'Chi tiêu định kỳ đến hạn',
  'SYSTEM_ANNOUNCEMENT': 'Thông báo hệ thống',
};

/// Backend thêm loại mới trước khi app cập nhật thì vẫn hiện được — bằng chính mã loại.
String notificationTypeLabel(String type) => notificationTypeLabels[type] ?? type;

/// Màn mở khi bấm vào một thông báo; `null` = không có màn đích (lời mời kết bạn, thông báo hệ thống).
String? routeForNotification(Map<String, String> data) {
  final groupId = data['groupId'];
  if (groupId == null || groupId.isEmpty) return null;
  return '${AppRoute.groups}/$groupId';
}
```

- [ ] **Step 4: API**

Tạo `mobile/lib/features/notifications/data/notifications_api.dart`:

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../domain/notification_models.dart';

/// Gọi API cổng thông báo (spec Mục 9.1, 9.2). Mọi phản hồi của backend bọc trong `{ data: ... }`.
class NotificationsApi {
  NotificationsApi({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<NotificationPage> list({String? cursor, int limit = 20}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/notifications',
      queryParameters: {'limit': limit, if (cursor != null) 'cursor': cursor},
    );
    final data = _data(response) as Map<String, dynamic>? ?? const <String, dynamic>{};
    final items = (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AppNotification.fromJson)
        .toList();
    return NotificationPage(items: items, nextCursor: data['nextCursor'] as String?);
  }

  Future<int> unreadCount() async {
    final data = _data(await _dio.get<Map<String, dynamic>>('/notifications/unread-count')) as Map<String, dynamic>?;
    return data?['count'] as int? ?? 0;
  }

  Future<void> markRead(String id) async {
    await _dio.post<void>('/notifications/$id/read');
  }

  Future<void> markAllRead() async {
    await _dio.post<void>('/notifications/read-all');
  }

  Future<NotificationSettings> getSettings() async {
    final data = _data(await _dio.get<Map<String, dynamic>>('/notification-settings')) as Map<String, dynamic>;
    return NotificationSettings.fromJson(data);
  }

  /// Gửi đúng một dòng: màn cài đặt đổi từng công tắc một.
  Future<void> updateSetting(NotificationSettingItem item) async {
    await _dio.put<void>('/notification-settings', data: {
      'items': [
        {'channelKey': item.channelKey, 'type': item.type, 'enabled': item.enabled},
      ],
    });
  }

  Future<void> registerDeviceToken({required String token, required String platform}) async {
    await _dio.post<void>('/device-tokens', data: {'token': token, 'platform': platform});
  }

  /// Token FCM có `:` — mã hoá để chắc chắn nằm gọn trong một đoạn đường dẫn.
  Future<void> unregisterDeviceToken(String token) async {
    await _dio.delete<void>('/device-tokens/${Uri.encodeComponent(token)}');
  }

  Future<BroadcastResult> broadcast({required String title, required String body}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/admin/notifications/broadcast',
      data: {'title': title, 'body': body},
    );
    final data = _data(response) as Map<String, dynamic>;
    return BroadcastResult(inbox: data['inbox'] as int, push: data['push'] as int);
  }

  Object? _data(Response<Map<String, dynamic>> response) => response.data?['data'];
}

final notificationsApiProvider = Provider<NotificationsApi>((ref) {
  return NotificationsApi(dio: ref.watch(dioProvider));
});
```

- [ ] **Step 5: Chạy lại, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/notifications/notifications_api_test.dart`
Expected: PASS, 13 test.

- [ ] **Step 6: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add mobile/lib/features/notifications/domain mobile/lib/features/notifications/data mobile/test/features/notifications/notifications_api_test.dart
git commit -m "feat(mobile): mô hình và API cổng thông báo"
```

---

### Task 3: Vòng đời token — `PushMessagingClient` và `PushRegistrar`

**Files:**
- Modify: `mobile/pubspec.yaml`, `mobile/pubspec.lock` (qua `flutter pub add`)
- Create: `mobile/lib/features/notifications/push/push_messaging_client.dart`
- Create: `mobile/lib/features/notifications/push/firebase_push_messaging_client.dart`
- Create: `mobile/lib/features/notifications/push/push_registrar.dart`
- Create: `mobile/test/support/notification_fakes.dart`
- Test: `mobile/test/features/notifications/push_registrar_test.dart`

**Interfaces:**
- Consumes: `NotificationsApi`, `notificationsApiProvider` (Task 2).
- Produces:
  - `class PushMessage { String? title; String? body; Map<String,String> data }`
  - `abstract class PushMessagingClient { Future<bool> requestPermission(); Future<String?> getToken(); Stream<String> get onTokenRefresh; Stream<PushMessage> get onForegroundMessage; Stream<PushMessage> get onMessageOpenedApp; Future<PushMessage?> getInitialMessage(); }`
  - `final pushMessagingClientProvider = Provider<PushMessagingClient>`
  - `final pushPlatformProvider = Provider<String?>` — `'android'` | `'ios'` | `null`
  - `class PushRegistrar { Future<void> register(); Future<void> unregister(); }` — **không bao giờ ném**
  - `final pushRegistrarProvider = Provider<PushRegistrar>`
  - Test support: `FakeNotificationsApi`, `FakePushClient`, `AppNotification notification(String id, {...})`

- [ ] **Step 1: Thêm `firebase_messaging` và kiểm hai điều kiện nền**

```bash
cd mobile && flutter pub add firebase_messaging
flutter pub deps --style=compact | grep -E "firebase_(core|messaging) "
find "$LOCALAPPDATA/Pub/Cache/hosted/pub.dev" -path "*firebase_messaging-*/android/src/main/AndroidManifest.xml" | xargs grep -n "POST_NOTIFICATIONS"
```

Expected: `pub add` chọn được bản tương thích `firebase_core` 3.x mà không đòi nâng `firebase_core`; dòng `deps` in ra cả hai gói; lệnh cuối in một dòng `android.permission.POST_NOTIFICATIONS` (plugin tự khai quyền này, cần cho Android 13+). Nếu lệnh cuối **không** in gì, thêm vào `mobile/android/app/src/main/AndroidManifest.xml`, ngay trong thẻ `<manifest>`:

```xml
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
```

- [ ] **Step 2: Viết bản giả dùng chung cho mọi test thông báo**

Tạo `mobile/test/support/notification_fakes.dart`:

```dart
import 'dart:async';

import 'package:group_expense/features/notifications/data/notifications_api.dart';
import 'package:group_expense/features/notifications/domain/notification_models.dart';
import 'package:group_expense/features/notifications/push/push_messaging_client.dart';

/// Một thông báo cho test. [read] = đã đọc.
AppNotification notification(
  String id, {
  bool read = false,
  String type = 'EXPENSE_CREATED',
  Map<String, String> data = const {},
  DateTime? createdAt,
}) {
  final at = createdAt ?? DateTime(2026, 11, 4, 9);
  return AppNotification(
    id: id,
    type: type,
    title: 'Tiêu đề $id',
    body: 'Nội dung $id',
    data: data,
    readAt: read ? at : null,
    createdAt: at,
  );
}

/// API giả: cấu hình kết quả bằng các trường công khai, đọc lại các lệnh đã gọi để kiểm.
class FakeNotificationsApi implements NotificationsApi {
  /// Trang trả về theo cursor; `null` là trang đầu.
  Map<String?, NotificationPage> pagesByCursor = {null: const NotificationPage(items: [], nextCursor: null)};
  int unread = 0;
  NotificationSettings settings = const NotificationSettings(channels: [], items: []);
  BroadcastResult broadcastResult = const BroadcastResult(inbox: 0, push: 0);

  /// Khác null thì MỌI lệnh ghi ném lỗi này.
  Object? failWith;

  final listCursors = <String?>[];
  int unreadCountCalls = 0;
  final markedRead = <String>[];
  int markAllReadCalls = 0;
  final updatedSettings = <NotificationSettingItem>[];
  final registeredTokens = <(String, String)>[];
  final unregisteredTokens = <String>[];
  final broadcasts = <(String, String)>[];

  void _maybeFail() {
    final error = failWith;
    if (error != null) throw error;
  }

  @override
  Future<NotificationPage> list({String? cursor, int limit = 20}) async {
    listCursors.add(cursor);
    return pagesByCursor[cursor]!;
  }

  @override
  Future<int> unreadCount() async {
    unreadCountCalls++;
    return unread;
  }

  @override
  Future<void> markRead(String id) async {
    _maybeFail();
    markedRead.add(id);
  }

  @override
  Future<void> markAllRead() async {
    _maybeFail();
    markAllReadCalls++;
  }

  @override
  Future<NotificationSettings> getSettings() async => settings;

  @override
  Future<void> updateSetting(NotificationSettingItem item) async {
    _maybeFail();
    updatedSettings.add(item);
  }

  @override
  Future<void> registerDeviceToken({required String token, required String platform}) async {
    _maybeFail();
    registeredTokens.add((token, platform));
  }

  @override
  Future<void> unregisterDeviceToken(String token) async {
    _maybeFail();
    unregisteredTokens.add(token);
  }

  @override
  Future<BroadcastResult> broadcast({required String title, required String body}) async {
    _maybeFail();
    broadcasts.add((title, body));
    return broadcastResult;
  }
}

/// Firebase Messaging giả: đẩy sự kiện bằng các StreamController.
class FakePushClient implements PushMessagingClient {
  bool granted = true;
  String? token = 'tok-1';
  int permissionRequests = 0;
  PushMessage? initialMessage;
  final tokenRefresh = StreamController<String>.broadcast();
  final foreground = StreamController<PushMessage>.broadcast();
  final opened = StreamController<PushMessage>.broadcast();

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return granted;
  }

  @override
  Future<String?> getToken() async => token;

  @override
  Stream<String> get onTokenRefresh => tokenRefresh.stream;

  @override
  Stream<PushMessage> get onForegroundMessage => foreground.stream;

  @override
  Stream<PushMessage> get onMessageOpenedApp => opened.stream;

  @override
  Future<PushMessage?> getInitialMessage() async => initialMessage;
}
```

- [ ] **Step 3: Viết test `PushRegistrar` (sẽ thất bại)**

Tạo `mobile/test/features/notifications/push_registrar_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/notifications/push/push_registrar.dart';

import '../../support/notification_fakes.dart';

void main() {
  late FakePushClient client;
  late FakeNotificationsApi api;

  PushRegistrar registrar({String? platform = 'android'}) =>
      PushRegistrar(client: client, api: api, platform: platform);

  setUp(() {
    client = FakePushClient();
    api = FakeNotificationsApi();
  });

  test('register: xin quyền rồi gửi token kèm nền tảng', () async {
    await registrar().register();

    expect(client.permissionRequests, 1);
    expect(api.registeredTokens, [('tok-1', 'android')]);
  });

  test('người dùng từ chối quyền thông báo → không gửi token', () async {
    client.granted = false;

    await registrar().register();

    expect(api.registeredTokens, isEmpty);
  });

  test('nền tảng không hỗ trợ push (web, desktop) → không làm gì cả', () async {
    await registrar(platform: null).register();

    expect(client.permissionRequests, 0);
    expect(api.registeredTokens, isEmpty);
  });

  test('token xoay vòng → đăng ký token mới', () async {
    await registrar().register();

    client.tokenRefresh.add('tok-2');
    await Future<void>.delayed(Duration.zero);

    expect(api.registeredTokens, [('tok-1', 'android'), ('tok-2', 'android')]);
  });

  test('register gọi nhiều lần chỉ nghe xoay vòng token MỘT lần', () async {
    final r = registrar();
    await r.register();
    await r.register();

    client.tokenRefresh.add('tok-2');
    await Future<void>.delayed(Duration.zero);

    expect(api.registeredTokens.where((t) => t.$1 == 'tok-2'), hasLength(1));
  });

  test('API lỗi → register KHÔNG ném: push hỏng không được làm hỏng việc đăng nhập', () async {
    api.failWith = Exception('mất mạng');

    await expectLater(registrar().register(), completes);
  });

  test('unregister xoá đúng token đã đăng ký và ngừng nghe xoay vòng', () async {
    final r = registrar();
    await r.register();

    await r.unregister();
    client.tokenRefresh.add('tok-2');
    await Future<void>.delayed(Duration.zero);

    expect(api.unregisteredTokens, ['tok-1']);
    expect(api.registeredTokens, [('tok-1', 'android')]);
  });

  test('unregister khi chưa đăng ký trong phiên này (vd đăng ký lỗi) → vẫn lấy token hiện tại để xoá', () async {
    await registrar().unregister();

    expect(api.unregisteredTokens, ['tok-1']);
  });

  test('unregister API lỗi → KHÔNG ném: đăng xuất phải luôn xong', () async {
    final r = registrar();
    await r.register();
    api.failWith = Exception('mất mạng');

    await expectLater(r.unregister(), completes);
  });
}
```

Run: `cd mobile && flutter test -j 1 test/features/notifications/push_registrar_test.dart`
Expected: FAIL — không tìm thấy `push_registrar.dart` / `push_messaging_client.dart`.

- [ ] **Step 4: Giao diện client và bản Firebase**

Tạo `mobile/lib/features/notifications/push/push_messaging_client.dart`:

```dart
/// Một thông báo đẩy, đã tách khỏi kiểu của firebase_messaging để phần còn lại test được bằng bản giả.
class PushMessage {
  const PushMessage({this.title, this.body, this.data = const {}});

  final String? title;
  final String? body;

  /// `data` của gói tin FCM: `type`, `groupId`, `notificationId`… Luôn là chuỗi.
  final Map<String, String> data;
}

/// Lớp mỏng bọc firebase_messaging — chỉ những gì app thật sự dùng.
abstract class PushMessagingClient {
  /// `true` khi được phép hiện thông báo (Android 13+ hỏi người dùng).
  Future<bool> requestPermission();

  Future<String?> getToken();

  Stream<String> get onTokenRefresh;

  /// Push tới khi app đang mở (hệ điều hành KHÔNG tự hiện lên khay).
  Stream<PushMessage> get onForegroundMessage;

  /// Người dùng bấm vào thông báo trên khay khi app đang chạy nền.
  Stream<PushMessage> get onMessageOpenedApp;

  /// Thông báo đã mở app từ trạng thái tắt hẳn (nếu có).
  Future<PushMessage?> getInitialMessage();
}
```

Tạo `mobile/lib/features/notifications/push/firebase_push_messaging_client.dart`:

```dart
import 'package:firebase_messaging/firebase_messaging.dart';

import 'push_messaging_client.dart';

/// Bản thật. Chỉ chạm `FirebaseMessaging.instance` khi thật sự được gọi (getter lười) — giống cách
/// `AuthService` làm với FirebaseAuth — để dựng đối tượng không đòi Firebase đã khởi tạo.
class FirebasePushMessagingClient implements PushMessagingClient {
  FirebasePushMessagingClient([FirebaseMessaging? messaging]) : _custom = messaging;

  final FirebaseMessaging? _custom;

  FirebaseMessaging get _messaging => _custom ?? FirebaseMessaging.instance;

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> getToken() => _messaging.getToken();

  @override
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  @override
  Stream<PushMessage> get onForegroundMessage => FirebaseMessaging.onMessage.map(_toPush);

  @override
  Stream<PushMessage> get onMessageOpenedApp => FirebaseMessaging.onMessageOpenedApp.map(_toPush);

  @override
  Future<PushMessage?> getInitialMessage() async {
    final message = await _messaging.getInitialMessage();
    return message == null ? null : _toPush(message);
  }

  static PushMessage _toPush(RemoteMessage message) => PushMessage(
        title: message.notification?.title,
        body: message.notification?.body,
        data: message.data.map((key, value) => MapEntry(key, '$value')),
      );
}
```

- [ ] **Step 5: `PushRegistrar`**

Tạo `mobile/lib/features/notifications/push/push_registrar.dart`:

```dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../data/notifications_api.dart';
import 'firebase_push_messaging_client.dart';
import 'push_messaging_client.dart';

/// Vòng đời token FCM: đăng ký khi có phiên, đăng ký lại khi token xoay vòng, huỷ khi đăng xuất.
///
/// KHÔNG BAO GIỜ ném lỗi — không nhận được push là chuyện nhỏ hơn hẳn việc đăng nhập hay đăng xuất
/// bị hỏng (cùng nguyên tắc với QĐ-14 phía backend).
class PushRegistrar {
  PushRegistrar({required PushMessagingClient client, required NotificationsApi api, required String? platform})
      : _client = client,
        _api = api,
        _platform = platform;

  final PushMessagingClient _client;
  final NotificationsApi _api;

  /// `'android'` | `'ios'`; `null` = nền tảng chưa hỗ trợ push → không làm gì.
  final String? _platform;

  String? _token;
  StreamSubscription<String>? _refreshSubscription;

  /// Gọi mỗi khi VỪA có phiên (mở app khi đã đăng nhập, hoặc vừa đăng nhập xong).
  Future<void> register() async {
    final platform = _platform;
    if (platform == null) return;
    try {
      if (!await _client.requestPermission()) return;
      final token = await _client.getToken();
      if (token == null) return;
      await _api.registerDeviceToken(token: token, platform: platform);
      _token = token;
      _refreshSubscription ??= _client.onTokenRefresh.listen((next) => _registerRefreshed(next, platform));
    } catch (error, stackTrace) {
      AppLogger.error('Đăng ký nhận thông báo thất bại', context: 'PushRegistrar', error: error, stackTrace: stackTrace);
    }
  }

  /// Gọi TRƯỚC khi xoá JWT lúc đăng xuất: huỷ đăng ký cần phiên còn sống.
  Future<void> unregister() async {
    await _refreshSubscription?.cancel();
    _refreshSubscription = null;
    if (_platform == null) return;
    try {
      final token = _token ?? await _client.getToken();
      _token = null;
      if (token == null) return;
      await _api.unregisterDeviceToken(token);
    } catch (error, stackTrace) {
      AppLogger.error('Huỷ đăng ký nhận thông báo thất bại', context: 'PushRegistrar', error: error, stackTrace: stackTrace);
    }
  }

  Future<void> _registerRefreshed(String token, String platform) async {
    try {
      await _api.registerDeviceToken(token: token, platform: platform);
      _token = token;
    } catch (error, stackTrace) {
      AppLogger.error('Đăng ký token mới thất bại', context: 'PushRegistrar', error: error, stackTrace: stackTrace);
    }
  }
}

final pushMessagingClientProvider = Provider<PushMessagingClient>((ref) => FirebasePushMessagingClient());

/// Nền tảng gửi lên backend. Web/desktop chưa hỗ trợ push (web cần service worker) → `null`.
final pushPlatformProvider = Provider<String?>((ref) {
  if (kIsWeb) return null;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => null,
  };
});

final pushRegistrarProvider = Provider<PushRegistrar>((ref) {
  return PushRegistrar(
    client: ref.watch(pushMessagingClientProvider),
    api: ref.watch(notificationsApiProvider),
    platform: ref.watch(pushPlatformProvider),
  );
});
```

- [ ] **Step 6: Chạy lại, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/notifications/push_registrar_test.dart`
Expected: PASS, 9 test.

- [ ] **Step 7: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add mobile/pubspec.yaml mobile/pubspec.lock mobile/lib/features/notifications/push mobile/test/support/notification_fakes.dart mobile/test/features/notifications/push_registrar_test.dart
git commit -m "feat(mobile): đăng ký và huỷ token FCM theo vòng đời phiên đăng nhập"
```

(Nếu Step 1 phải sửa `AndroidManifest.xml` thì thêm file đó vào `git add`.)

---

### Task 4: Chuông có huy hiệu trên Home

**Files:**
- Modify: `mobile/lib/core/router/app_router.dart` (thêm hai hằng `AppRoute`)
- Create: `mobile/lib/features/notifications/presentation/unread_count_provider.dart`
- Create: `mobile/lib/features/notifications/presentation/notification_bell.dart`
- Modify: `mobile/lib/features/home/presentation/home_screen.dart`
- Test: `mobile/test/features/notifications/notification_bell_test.dart`

**Interfaces:**
- Consumes: `notificationsApiProvider` (Task 2); `FakeNotificationsApi` (Task 3).
- Produces: `AppRoute.notifications = '/notifications'`, `AppRoute.notificationSettings = '/notification-settings'`; `final unreadCountProvider = FutureProvider<int>`; `class NotificationBell extends ConsumerWidget`.

- [ ] **Step 1: Thêm hằng đường dẫn**

Trong `mobile/lib/core/router/app_router.dart`, lớp `AppRoute`, thêm sau dòng `static const String createExpense = '/expenses/new';`:

```dart
  static const String notifications = '/notifications';
  static const String notificationSettings = '/notification-settings';
```

- [ ] **Step 2: Viết test (sẽ thất bại)**

Tạo `mobile/test/features/notifications/notification_bell_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/router/app_router.dart';
import 'package:group_expense/features/notifications/data/notifications_api.dart';
import 'package:group_expense/features/notifications/presentation/notification_bell.dart';

import '../../support/notification_fakes.dart';

void main() {
  late FakeNotificationsApi api;

  Future<void> pumpBell(WidgetTester tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Center(child: NotificationBell()))),
      GoRoute(
        path: AppRoute.notifications,
        builder: (_, __) => Scaffold(appBar: AppBar(), body: const Text('HỘP THƯ')),
      ),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [notificationsApiProvider.overrideWithValue(api)],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
  }

  setUp(() => api = FakeNotificationsApi());

  testWidgets('có thông báo chưa đọc → hiện số trên huy hiệu', (tester) async {
    api.unread = 3;
    await pumpBell(tester);

    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('không có thông báo chưa đọc → không hiện số', (tester) async {
    api.unread = 0;
    await pumpBell(tester);

    expect(find.text('0'), findsNothing);
  });

  testWidgets('trên 99 → hiện 99+', (tester) async {
    api.unread = 150;
    await pumpBell(tester);

    expect(find.text('99+'), findsOneWidget);
  });

  testWidgets('bấm chuông mở hộp thư; quay lại thì tải lại số chưa đọc', (tester) async {
    api.unread = 2;
    await pumpBell(tester);

    await tester.tap(find.byType(NotificationBell));
    await tester.pumpAndSettle();
    expect(find.text('HỘP THƯ'), findsOneWidget);

    api.unread = 0; // người dùng đã đọc hết trong hộp thư
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(api.unreadCountCalls, 2);
    expect(find.text('2'), findsNothing);
  });
}
```

Run: `cd mobile && flutter test -j 1 test/features/notifications/notification_bell_test.dart`
Expected: FAIL — không tìm thấy `notification_bell.dart`.

- [ ] **Step 3: Provider số chưa đọc**

Tạo `mobile/lib/features/notifications/presentation/unread_count_provider.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/notifications_api.dart';

/// Số thông báo chưa đọc cho huy hiệu chuông. Ai làm đổi số này (đọc, đọc tất cả, push mới tới) thì
/// `ref.invalidate(unreadCountProvider)`. Lỗi (mất mạng) thì chuông chỉ không có huy hiệu.
final unreadCountProvider = FutureProvider<int>((ref) {
  return ref.watch(notificationsApiProvider).unreadCount();
});
```

- [ ] **Step 4: Widget chuông**

Tạo `mobile/lib/features/notifications/presentation/notification_bell.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import 'unread_count_provider.dart';

/// Chuông trên Home: huy hiệu số chưa đọc, bấm mở hộp thư.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final count = ref.watch(unreadCountProvider).value ?? 0;

    return Semantics(
      button: true,
      label: count > 0 ? 'Thông báo, $count chưa đọc' : 'Thông báo',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () async {
          await context.push(AppRoute.notifications);
          if (!context.mounted) return;
          ref.invalidate(unreadCountProvider); // đọc xong quay lại thì huy hiệu phải đúng
        },
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: colorScheme.shadow.withValues(alpha: 0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Badge(
            isLabelVisible: count > 0,
            label: Text(count > 99 ? '99+' : '$count'),
            child: Icon(Icons.notifications_none_rounded, color: colorScheme.onSurfaceVariant, size: 22),
          ),
        ),
      ),
    );
  }
}
```

- [ ] **Step 5: Thay chuông trang trí ở Home**

Trong `mobile/lib/features/home/presentation/home_screen.dart`:

1. Thêm import: `import '../../notifications/presentation/notification_bell.dart';`
2. Trong `_buildHeader`, thay toàn bộ khối bắt đầu bằng `// Notification bell` (cái `Container(width: 40, height: 40, ...)` chứa `Icon(Icons.notifications_none_rounded, ...)`, kết thúc ngay trước `],` đóng `children` của `Row`) bằng:

```dart
          // Chuông thông báo — huy hiệu số chưa đọc, bấm mở hộp thư
          const NotificationBell(),
```

- [ ] **Step 6: Chạy lại, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/notifications/notification_bell_test.dart`
Expected: PASS, 4 test.

- [ ] **Step 7: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add mobile/lib/core/router/app_router.dart mobile/lib/features/notifications/presentation/unread_count_provider.dart mobile/lib/features/notifications/presentation/notification_bell.dart mobile/lib/features/home/presentation/home_screen.dart mobile/test/features/notifications/notification_bell_test.dart
git commit -m "feat(mobile): chuông thông báo có huy hiệu chưa đọc trên Home"
```

---

### Task 5: Màn hộp thư

**Files:**
- Create: `mobile/lib/features/notifications/presentation/notification_inbox_notifier.dart`
- Create: `mobile/lib/features/notifications/presentation/notifications_screen.dart`
- Modify: `mobile/lib/core/router/app_router.dart` (đăng ký route)
- Test: `mobile/test/features/notifications/notifications_screen_test.dart`

**Interfaces:**
- Consumes: `NotificationsApi`, `AppNotification`, `routeForNotification` (Task 2); `unreadCountProvider`, `AppRoute.notifications` (Task 4).
- Produces: `class InboxState { items, nextCursor, loadingMore }`; `final notificationInboxProvider = AsyncNotifierProvider.autoDispose<NotificationInboxNotifier, InboxState>` với `loadMore()`, `markRead(id)`, `markAllRead()`; `class NotificationsScreen`.

- [ ] **Step 1: Viết test (sẽ thất bại)**

Tạo `mobile/test/features/notifications/notifications_screen_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/features/notifications/data/notifications_api.dart';
import 'package:group_expense/features/notifications/domain/notification_models.dart';
import 'package:group_expense/features/notifications/presentation/notifications_screen.dart';

import '../../support/notification_fakes.dart';

void main() {
  late FakeNotificationsApi api;

  Future<void> pumpInbox(WidgetTester tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const NotificationsScreen()),
      GoRoute(path: '/groups/:id', builder: (_, state) => Text('NHÓM ${state.pathParameters['id']}')),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [notificationsApiProvider.overrideWithValue(api)],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
  }

  setUp(() => api = FakeNotificationsApi());

  testWidgets('hiện danh sách; thông báo chưa đọc có chấm, đã đọc thì không', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1'), notification('n2', read: true)], nextCursor: null),
    };
    await pumpInbox(tester);

    expect(find.text('Tiêu đề n1'), findsOneWidget);
    expect(find.text('Tiêu đề n2'), findsOneWidget);
    expect(find.byKey(const ValueKey('unread-dot-n1')), findsOneWidget);
    expect(find.byKey(const ValueKey('unread-dot-n2')), findsNothing);
  });

  testWidgets('bấm thông báo chưa đọc → đánh dấu đã đọc rồi mở nhóm', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1', data: {'groupId': 'g1'})], nextCursor: null),
    };
    await pumpInbox(tester);

    await tester.tap(find.text('Tiêu đề n1'));
    await tester.pumpAndSettle();

    expect(api.markedRead, ['n1']);
    expect(find.text('NHÓM g1'), findsOneWidget);
  });

  testWidgets('thông báo không có màn đích (lời mời kết bạn) → chỉ đánh dấu đã đọc, ở lại hộp thư', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1', type: 'FRIEND_REQUEST')], nextCursor: null),
    };
    await pumpInbox(tester);

    await tester.tap(find.text('Tiêu đề n1'));
    await tester.pumpAndSettle();

    expect(api.markedRead, ['n1']);
    expect(find.byKey(const ValueKey('unread-dot-n1')), findsNothing);
    expect(find.text('Tiêu đề n1'), findsOneWidget);
  });

  testWidgets('bấm thông báo đã đọc → không gọi đánh dấu lần nữa', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1', read: true)], nextCursor: null),
    };
    await pumpInbox(tester);

    await tester.tap(find.text('Tiêu đề n1'));
    await tester.pumpAndSettle();

    expect(api.markedRead, isEmpty);
  });

  testWidgets('đánh dấu đã đọc lỗi → chấm hiện lại và báo lỗi', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1')], nextCursor: null),
    };
    api.failWith = Exception('mất mạng');
    await pumpInbox(tester);

    await tester.tap(find.text('Tiêu đề n1'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('unread-dot-n1')), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('"Đọc tất cả" → gọi API một lần, mọi chấm biến mất', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1'), notification('n2')], nextCursor: null),
    };
    await pumpInbox(tester);

    await tester.tap(find.text('Đọc tất cả'));
    await tester.pumpAndSettle();

    expect(api.markAllReadCalls, 1);
    expect(find.byKey(const ValueKey('unread-dot-n1')), findsNothing);
    expect(find.byKey(const ValueKey('unread-dot-n2')), findsNothing);
  });

  testWidgets('không có gì chưa đọc → nút "Đọc tất cả" bị khoá', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1', read: true)], nextCursor: null),
    };
    await pumpInbox(tester);

    final button = tester.widget<TextButton>(find.widgetWithText(TextButton, 'Đọc tất cả'));
    expect(button.onPressed, isNull);
  });

  testWidgets('hộp thư rỗng → câu báo rõ ràng', (tester) async {
    await pumpInbox(tester);

    expect(find.text('Chưa có thông báo nào'), findsOneWidget);
  });

  testWidgets('"Tải thêm" nối trang sau vào cuối danh sách', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1')], nextCursor: 'c2'),
      'c2': NotificationPage(items: [notification('n2')], nextCursor: null),
    };
    await pumpInbox(tester);

    await tester.tap(find.text('Tải thêm'));
    await tester.pumpAndSettle();

    expect(api.listCursors, [null, 'c2']);
    expect(find.text('Tiêu đề n2'), findsOneWidget);
    expect(find.text('Tải thêm'), findsNothing);
  });
}
```

Run: `cd mobile && flutter test -j 1 test/features/notifications/notifications_screen_test.dart`
Expected: FAIL — không tìm thấy `notifications_screen.dart`.

- [ ] **Step 2: Notifier**

Tạo `mobile/lib/features/notifications/presentation/notification_inbox_notifier.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/notifications_api.dart';
import '../domain/notification_models.dart';
import 'unread_count_provider.dart';

class InboxState {
  const InboxState({required this.items, required this.nextCursor, this.loadingMore = false});

  final List<AppNotification> items;
  final String? nextCursor;
  final bool loadingMore;

  InboxState copyWith({List<AppNotification>? items, bool? loadingMore}) =>
      InboxState(items: items ?? this.items, nextCursor: nextCursor, loadingMore: loadingMore ?? this.loadingMore);
}

/// Hộp thư. Đánh dấu đã đọc cập nhật màn hình NGAY rồi mới gọi API; API lỗi thì trả lại đúng như cũ và
/// ném lỗi để màn hình báo — người dùng không được thấy "đã đọc" khi server chưa ghi nhận.
class NotificationInboxNotifier extends AsyncNotifier<InboxState> {
  NotificationsApi get _api => ref.read(notificationsApiProvider);

  @override
  Future<InboxState> build() async {
    final page = await ref.watch(notificationsApiProvider).list();
    return InboxState(items: page.items, nextCursor: page.nextCursor);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || current.nextCursor == null || current.loadingMore) return;
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final page = await _api.list(cursor: current.nextCursor);
      state = AsyncData(InboxState(items: [...current.items, ...page.items], nextCursor: page.nextCursor));
    } catch (_) {
      state = AsyncData(current);
      rethrow;
    }
  }

  Future<void> markRead(String id) async {
    final before = state.value;
    if (before == null) return;
    final now = DateTime.now();
    state = AsyncData(before.copyWith(items: [for (final n in before.items) n.id == id ? n.markedRead(now) : n]));
    try {
      await _api.markRead(id);
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
    ref.invalidate(unreadCountProvider);
  }

  Future<void> markAllRead() async {
    final before = state.value;
    if (before == null) return;
    final now = DateTime.now();
    state = AsyncData(before.copyWith(items: [for (final n in before.items) n.markedRead(now)]));
    try {
      await _api.markAllRead();
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
    ref.invalidate(unreadCountProvider);
  }
}

/// autoDispose: mở lại màn là tải lại từ đầu.
final notificationInboxProvider =
    AsyncNotifierProvider.autoDispose<NotificationInboxNotifier, InboxState>(NotificationInboxNotifier.new);
```

- [ ] **Step 3: Màn hình**

Tạo `mobile/lib/features/notifications/presentation/notifications_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../domain/notification_models.dart';
import 'notification_inbox_notifier.dart';

/// Hộp thư thông báo. Chỉ đánh dấu đã đọc khi người dùng CHỦ ĐỘNG bấm (một dòng, hoặc "Đọc tất cả") —
/// mở màn này không tính (spec Mục 12, như GitHub/Plane/Gmail).
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(notificationInboxProvider);
    final notifier = ref.read(notificationInboxProvider.notifier);
    final hasUnread = inbox.value?.items.any((n) => !n.isRead) ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo'),
        actions: [
          TextButton(
            onPressed: hasUnread ? () => _run(context, notifier.markAllRead) : null,
            child: const Text('Đọc tất cả'),
          ),
        ],
      ),
      body: AsyncValueView<InboxState>(
        value: inbox,
        onRetry: () => ref.invalidate(notificationInboxProvider),
        data: (state) {
          if (state.items.isEmpty) {
            return const EmptyStateView(message: 'Chưa có thông báo nào', icon: Icons.notifications_none_rounded);
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(notificationInboxProvider.future),
            child: ListView.builder(
              itemCount: state.items.length + (state.nextCursor == null ? 0 : 1),
              itemBuilder: (context, index) {
                if (index == state.items.length) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: state.loadingMore
                          ? const CircularProgressIndicator()
                          : OutlinedButton(
                              onPressed: () => _run(context, notifier.loadMore),
                              child: const Text('Tải thêm'),
                            ),
                    ),
                  );
                }
                final notification = state.items[index];
                return _NotificationTile(
                  notification: notification,
                  onTap: () => _open(context, ref, notification),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref, AppNotification notification) async {
    if (!notification.isRead) {
      final ok = await _run(context, () => ref.read(notificationInboxProvider.notifier).markRead(notification.id));
      if (!ok) return;
    }
    final route = routeForNotification(notification.data);
    if (route != null && context.mounted) context.push(route);
  }

  /// Chạy một thao tác; lỗi thì báo bằng SnackBar thay vì để văng. `true` nếu thành công.
  static Future<bool> _run(BuildContext context, Future<void> Function() action) async {
    try {
      await action();
      return true;
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(userMessage(error))));
      }
      return false;
    }
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      key: ValueKey('notification-${notification.id}'),
      leading: Icon(_iconFor(notification.type), color: colorScheme.primary),
      title: Text(
        notification.title,
        style: TextStyle(fontWeight: notification.isRead ? FontWeight.normal : FontWeight.bold),
      ),
      subtitle: Text('${notification.body}\n${formatActivityTime(notification.createdAt)}'),
      isThreeLine: true,
      trailing: notification.isRead
          ? null
          : Container(
              key: ValueKey('unread-dot-${notification.id}'),
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: colorScheme.primary, shape: BoxShape.circle),
            ),
      onTap: onTap,
    );
  }

  static IconData _iconFor(String type) => switch (type) {
        'DEBT_REMINDER' => Icons.alarm_rounded,
        'FRIEND_REQUEST' => Icons.person_add_alt_1_rounded,
        'GROUP_MEMBER_ADDED' => Icons.group_add_rounded,
        'SYSTEM_ANNOUNCEMENT' => Icons.campaign_rounded,
        _ when type.startsWith('SETTLEMENT_') => Icons.payments_rounded,
        _ => Icons.receipt_long_rounded,
      };
}
```

- [ ] **Step 4: Đăng ký route**

Trong `mobile/lib/core/router/app_router.dart`:

1. Thêm import: `import '../../features/notifications/presentation/notifications_screen.dart';`
2. Ngay trước dòng `// >>> Các route của từng tính năng được thêm vào đây <<<`, thêm:

```dart
      // ── Hộp thư thông báo (ngoài shell, có nút quay lại) ──
      GoRoute(
        path: AppRoute.notifications,
        name: 'notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),

```

- [ ] **Step 5: Chạy lại, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/notifications/notifications_screen_test.dart`
Expected: PASS, 9 test.

- [ ] **Step 6: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add mobile/lib/features/notifications/presentation/notification_inbox_notifier.dart mobile/lib/features/notifications/presentation/notifications_screen.dart mobile/lib/core/router/app_router.dart mobile/test/features/notifications/notifications_screen_test.dart
git commit -m "feat(mobile): màn hộp thư thông báo"
```

---

### Task 6: Nhận push — app đang mở và lúc bấm vào thông báo; nối vào vòng đời app

**Files:**
- Create: `mobile/lib/features/notifications/push/push_event_handler.dart`
- Create: `mobile/lib/features/notifications/push/push_events_provider.dart`
- Modify: `mobile/lib/main.dart`
- Modify: `mobile/lib/features/profile/presentation/profile_screen.dart` (đăng xuất)
- Test: `mobile/test/features/notifications/push_event_handler_test.dart`
- Test: `mobile/test/features/profile/profile_screen_test.dart` (thêm một test đăng xuất)

**Interfaces:**
- Consumes: `PushMessage`, `pushMessagingClientProvider`, `pushPlatformProvider`, `pushRegistrarProvider` (Task 3); `NotificationsApi` (Task 2); `unreadCountProvider` (Task 4); `notificationInboxProvider` (Task 5); `routerProvider`, `AppRoute`.
- Produces: `class PushEventHandler { Future<void> handleOpened(PushMessage); void handleForeground(PushMessage); }`; `final scaffoldMessengerKeyProvider`; `final pushEventsProvider = Provider.autoDispose<void>`.

- [ ] **Step 1: Viết test handler (sẽ thất bại)**

Tạo `mobile/test/features/notifications/push_event_handler_test.dart`:

```dart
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

    test('không có màn đích (lời mời kết bạn, thông báo hệ thống) → mở hộp thư', () async {
      await handler.handleOpened(const PushMessage(data: {'notificationId': 'n1', 'type': 'FRIEND_REQUEST'}));

      expect(routes, [AppRoute.notifications]);
    });

    test('gói tin cũ không có notificationId → không đánh dấu, vẫn mở đúng màn', () async {
      await handler.handleOpened(const PushMessage(data: {'groupId': 'g1'}));

      expect(api.markedRead, isEmpty);
      expect(routes, ['/groups/g1']);
    });

    test('đánh dấu đã đọc lỗi → không ném, vẫn mở màn', () async {
      api.failWith = Exception('mất mạng');

      await expectLater(handler.handleOpened(const PushMessage(data: {'notificationId': 'n1', 'groupId': 'g1'})), completes);
      expect(routes, ['/groups/g1']);
    });
  });

  group('push tới khi app đang mở', () {
    test('hiện banner kèm màn đích, cập nhật huy hiệu, KHÔNG đánh dấu đã đọc', () {
      const message = PushMessage(title: 'Khoản chi mới', body: 'Ăn trưa', data: {'notificationId': 'n1', 'groupId': 'g1'});

      handler.handleForeground(message);

      expect(banners.single.$1, same(message));
      expect(banners.single.$2, '/groups/g1');
      expect(refreshes, 1);
      expect(api.markedRead, isEmpty);
    });
  });
}
```

Run: `cd mobile && flutter test -j 1 test/features/notifications/push_event_handler_test.dart`
Expected: FAIL — không tìm thấy `push_event_handler.dart`.

- [ ] **Step 2: Handler**

Tạo `mobile/lib/features/notifications/push/push_event_handler.dart`:

```dart
import '../../../core/logging/app_logger.dart';
import '../../../core/router/app_router.dart';
import '../data/notifications_api.dart';
import '../domain/notification_models.dart';
import 'push_messaging_client.dart';

/// Xử lý hai loại sự kiện push. Thuần logic — mọi thứ đụng tới UI đi qua các hàm được truyền vào.
class PushEventHandler {
  PushEventHandler({
    required NotificationsApi api,
    required void Function(String route) navigate,
    required void Function(PushMessage message, String? route) showBanner,
    required void Function() refresh,
  })  : _api = api,
        _navigate = navigate,
        _showBanner = showBanner,
        _refresh = refresh;

  final NotificationsApi _api;
  final void Function(String route) _navigate;
  final void Function(PushMessage message, String? route) _showBanner;
  final void Function() _refresh;

  /// Người dùng bấm vào thông báo trên khay → đó là bấm vào MỘT thông báo cụ thể → đã đọc (spec Mục 12).
  /// Không có màn đích thì mở hộp thư, để cú bấm không rơi vào khoảng không.
  Future<void> handleOpened(PushMessage message) async {
    final id = message.data['notificationId'];
    if (id != null && id.isNotEmpty) {
      try {
        await _api.markRead(id);
      } catch (error, stackTrace) {
        AppLogger.error('Đánh dấu đã đọc thất bại', context: 'PushEventHandler', error: error, stackTrace: stackTrace);
      }
    }
    _refresh();
    _navigate(routeForNotification(message.data) ?? AppRoute.notifications);
  }

  /// App đang mở thì hệ điều hành không hiện lên khay → hiện banner trong app. KHÔNG đánh dấu đã đọc:
  /// thấy banner lướt qua không phải là đã xử lý.
  void handleForeground(PushMessage message) {
    _refresh();
    _showBanner(message, routeForNotification(message.data));
  }
}
```

- [ ] **Step 3: Chạy lại, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/notifications/push_event_handler_test.dart`
Expected: PASS, 5 test.

- [ ] **Step 4: Nối luồng Firebase vào handler**

Tạo `mobile/lib/features/notifications/push/push_events_provider.dart`:

```dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_router.dart';
import '../data/notifications_api.dart';
import '../presentation/notification_inbox_notifier.dart';
import '../presentation/unread_count_provider.dart';
import 'push_event_handler.dart';
import 'push_messaging_client.dart';
import 'push_registrar.dart';

/// Key của ScaffoldMessenger gốc — để hiện banner push từ ngoài cây widget. Gắn vào `MaterialApp.router`.
final scaffoldMessengerKeyProvider = Provider<GlobalKey<ScaffoldMessengerState>>(
  (ref) => GlobalKey<ScaffoldMessengerState>(),
);

/// Nghe sự kiện push. `GroupExpenseApp` chỉ watch provider này khi ĐÃ đăng nhập; đăng xuất thì nó bị huỷ
/// (autoDispose) và mọi subscription được đóng.
final pushEventsProvider = Provider.autoDispose<void>((ref) {
  if (ref.watch(pushPlatformProvider) == null) return;
  final client = ref.watch(pushMessagingClientProvider);
  final router = ref.watch(routerProvider);
  final messenger = ref.watch(scaffoldMessengerKeyProvider);

  final handler = PushEventHandler(
    api: ref.watch(notificationsApiProvider),
    navigate: (route) => router.push(route),
    refresh: () {
      ref.invalidate(unreadCountProvider);
      ref.invalidate(notificationInboxProvider);
    },
    showBanner: (PushMessage message, String? route) {
      final text = [message.title, message.body].whereType<String>().join('\n');
      messenger.currentState?.showSnackBar(SnackBar(
        content: Text(text),
        action: route == null ? null : SnackBarAction(label: 'Xem', onPressed: () => router.push(route)),
      ));
    },
  );

  final subscriptions = [
    client.onForegroundMessage.listen(handler.handleForeground),
    client.onMessageOpenedApp.listen(handler.handleOpened),
  ];
  // Mở app từ trạng thái TẮT HẲN bằng cú bấm vào thông báo: chờ khung hình đầu để router sẵn sàng.
  unawaited(client.getInitialMessage().then((message) {
    if (message == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(handler.handleOpened(message)));
  }));
  ref.onDispose(() {
    for (final subscription in subscriptions) {
      unawaited(subscription.cancel());
    }
  });
});
```

- [ ] **Step 5: Nối vào `main.dart`**

Trong `mobile/lib/main.dart`:

1. Thêm `import 'dart:async';` lên đầu (cho `unawaited`), và:

```dart
import 'features/notifications/push/push_events_provider.dart';
import 'features/notifications/push/push_registrar.dart';
```

2. Trong `GroupExpenseApp.build`, ngay sau dòng `final isDarkMode = ...;`, thêm:

```dart

    // Đăng ký nhận push mỗi khi VỪA có phiên: mở app khi đã đăng nhập, hoặc vừa đăng nhập xong
    // (màn đăng nhập invalidate authStatusProvider). Đang có phiên mà provider tính lại thì bỏ qua.
    ref.listen<AsyncValue<AuthStatus>>(authStatusProvider, (previous, next) {
      if (next.value == AuthStatus.authenticated && previous?.value != AuthStatus.authenticated) {
        unawaited(ref.read(pushRegistrarProvider).register());
      }
    });
    // Chỉ nghe push khi đã đăng nhập: chưa đăng nhập thì không có gì để mở, và test khởi động app
    // (test/widget_test.dart) không phải đụng tới Firebase.
    if (authenticated) ref.watch(pushEventsProvider);
```

3. Trong `MaterialApp.router(...)`, thêm tham số (ngay sau `routerConfig: router,`):

```dart
      scaffoldMessengerKey: ref.watch(scaffoldMessengerKeyProvider),
```

- [ ] **Step 6: Huỷ token TRƯỚC khi đăng xuất — test trước**

Trong `mobile/test/features/profile/profile_screen_test.dart`:

1. Thêm import:

```dart
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/auth/auth_service.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/features/notifications/push/push_registrar.dart';

import '../../support/in_memory_local_store.dart';
```

(bỏ dòng nào đã có sẵn trong file).

2. Thêm hai lớp giả ở cuối file:

```dart
/// Ghi lại thứ tự các bước đăng xuất vào [events] dùng chung.
class _OrderedAuthService implements AuthService {
  _OrderedAuthService(this.events);
  final List<String> events;

  @override
  Future<void> signOut() async => events.add('signOut');

  @override
  Future<AuthStatus> checkSession() async => AuthStatus.unauthenticated;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _OrderedPushRegistrar implements PushRegistrar {
  _OrderedPushRegistrar(this.events);
  final List<String> events;

  @override
  Future<void> unregister() async => events.add('unregister');

  @override
  Future<void> register() async {}
}
```

3. Thêm test (trong `main()`, cạnh test `'shows logout confirmation dialog when logout is clicked'`):

```dart
    testWidgets('đăng xuất: huỷ token push TRƯỚC khi xoá phiên — huỷ đăng ký cần JWT còn sống', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      final events = <String>[];
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const ProfileScreen()),
        GoRoute(path: '/login', builder: (_, __) => const Text('ĐĂNG NHẬP')),
      ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(FakePayoutAccountService()),
            localStoreProvider.overrideWithValue(InMemoryLocalStore()),
            authServiceProvider.overrideWithValue(_OrderedAuthService(events)),
            pushRegistrarProvider.overrideWithValue(_OrderedPushRegistrar(events)),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Đăng xuất'));
      await tester.tap(find.text('Đăng xuất'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Đăng xuất'));
      await tester.pumpAndSettle();

      expect(events, ['unregister', 'signOut']);
      expect(find.text('ĐĂNG NHẬP'), findsOneWidget);
    });
```

Run: `cd mobile && flutter test -j 1 test/features/profile/profile_screen_test.dart`
Expected: FAIL ở test mới — `events` là `['signOut']` (chưa có bước huỷ token).

- [ ] **Step 7: Sửa luồng đăng xuất**

Trong `mobile/lib/features/profile/presentation/profile_screen.dart`:

1. Thêm import: `import '../../notifications/push/push_registrar.dart';`
2. Trong nút xác nhận của dialog đăng xuất, đổi:

```dart
              Navigator.pop(dialogContext);
              await ref.read(authServiceProvider).signOut();
```

thành:

```dart
              Navigator.pop(dialogContext);
              // Huỷ token push TRƯỚC: lệnh huỷ cần JWT, mà signOut() xoá JWT ở cuối. Không bao giờ ném.
              await ref.read(pushRegistrarProvider).unregister();
              await ref.read(authServiceProvider).signOut();
```

- [ ] **Step 8: Chạy lại test Hồ sơ và test khởi động app**

```bash
cd mobile && flutter test -j 1 test/features/profile/profile_screen_test.dart test/widget_test.dart
```

Expected: PASS toàn bộ. `test/widget_test.dart` vẫn qua là bằng chứng việc nghe push chỉ bật khi đã đăng nhập (chưa đăng nhập thì không chạm Firebase).

- [ ] **Step 9: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add mobile/lib/features/notifications/push/push_event_handler.dart mobile/lib/features/notifications/push/push_events_provider.dart mobile/lib/main.dart mobile/lib/features/profile/presentation/profile_screen.dart mobile/test/features/notifications/push_event_handler_test.dart mobile/test/features/profile/profile_screen_test.dart
git commit -m "feat(mobile): nhận push lúc đang mở app và lúc bấm vào thông báo; huỷ token trước khi đăng xuất"
```

---

### Task 7: Màn cài đặt thông báo; thay công tắc cũ trong Hồ sơ

**Files:**
- Create: `mobile/lib/features/notifications/presentation/notification_settings_screen.dart`
- Modify: `mobile/lib/core/router/app_router.dart` (đăng ký route)
- Modify: `mobile/lib/features/profile/presentation/profile_screen.dart` (dòng "Thông báo")
- Modify: `mobile/lib/features/profile/presentation/user_profile_notifier.dart` (xoá `toggleNotifications`)
- Modify: `mobile/lib/features/profile/domain/user_profile.dart` (xoá `notificationsEnabled`)
- Modify: `mobile/test/features/profile/user_profile_test.dart`
- Test: `mobile/test/features/notifications/notification_settings_screen_test.dart`

**Interfaces:**
- Consumes: `NotificationsApi.getSettings/updateSetting`, `NotificationSettings.replacing`, `NotificationSettingItem.withEnabled`, `notificationTypeLabel` (Task 2); `AppRoute.notificationSettings` (Task 4).
- Produces: `final notificationSettingsProvider = AsyncNotifierProvider.autoDispose<NotificationSettingsNotifier, NotificationSettings>` với `toggle(item, enabled)`; `class NotificationSettingsScreen`.

- [ ] **Step 1: Viết test (sẽ thất bại)**

Tạo `mobile/test/features/notifications/notification_settings_screen_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/features/notifications/data/notifications_api.dart';
import 'package:group_expense/features/notifications/domain/notification_models.dart';
import 'package:group_expense/features/notifications/presentation/notification_settings_screen.dart';

import '../../support/notification_fakes.dart';

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

void main() {
  late FakeNotificationsApi api;

  Future<void> pumpSettings(WidgetTester tester, {bool offline = false}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        notificationsApiProvider.overrideWithValue(api),
        if (offline) deviceOnlineProvider.overrideWith(_DeviceOffline.new),
      ],
      child: const MaterialApp(home: NotificationSettingsScreen()),
    ));
    await tester.pumpAndSettle();
  }

  SwitchListTile switchFor(WidgetTester tester, String type) =>
      tester.widget<SwitchListTile>(find.byKey(ValueKey('setting-PUSH-$type')));

  setUp(() {
    api = FakeNotificationsApi()
      ..settings = const NotificationSettings(
        channels: [NotificationChannelInfo(key: 'PUSH', label: 'Thông báo đẩy')],
        items: [
          NotificationSettingItem(channelKey: 'PUSH', type: 'DEBT_REMINDER', enabled: true, mandatory: true),
          NotificationSettingItem(channelKey: 'PUSH', type: 'EXPENSE_UPDATED', enabled: true, mandatory: false),
        ],
      );
  });

  testWidgets('hiện nhãn tiếng Việt theo từng kênh, kèm câu giải thích hộp thư vẫn giữ tin', (tester) async {
    await pumpSettings(tester);

    expect(find.text('Thông báo đẩy'), findsOneWidget);
    expect(find.text('Nhắc nợ'), findsOneWidget);
    expect(find.text('Khoản chi được sửa'), findsOneWidget);
    expect(find.textContaining('vẫn nằm trong hộp thư'), findsOneWidget);
  });

  testWidgets('nhắc nợ: công tắc bật, bị khoá, có chú thích bắt buộc', (tester) async {
    await pumpSettings(tester);

    final tile = switchFor(tester, 'DEBT_REMINDER');
    expect(tile.value, isTrue);
    expect(tile.onChanged, isNull);
    expect(find.text('Bắt buộc — không thể tắt'), findsOneWidget);
  });

  testWidgets('tắt một loại → công tắc tắt ngay và gửi đúng dòng lên API', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.byKey(const ValueKey('setting-PUSH-EXPENSE_UPDATED')));
    await tester.pumpAndSettle();

    expect(switchFor(tester, 'EXPENSE_UPDATED').value, isFalse);
    expect(api.updatedSettings.single.type, 'EXPENSE_UPDATED');
    expect(api.updatedSettings.single.enabled, isFalse);
  });

  testWidgets('API lỗi → công tắc trả về như cũ và báo lỗi', (tester) async {
    api.failWith = Exception('mất mạng');
    await pumpSettings(tester);

    await tester.tap(find.byKey(const ValueKey('setting-PUSH-EXPENSE_UPDATED')));
    await tester.pumpAndSettle();

    expect(switchFor(tester, 'EXPENSE_UPDATED').value, isTrue);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('mất mạng → mọi công tắc bị khoá', (tester) async {
    await pumpSettings(tester, offline: true);

    expect(switchFor(tester, 'EXPENSE_UPDATED').onChanged, isNull);
  });

  testWidgets('không có kênh nào đang bật → báo rõ ràng', (tester) async {
    api.settings = const NotificationSettings(channels: [], items: []);
    await pumpSettings(tester);

    expect(find.text('Hiện chưa có kênh thông báo nào được bật'), findsOneWidget);
  });
}
```

Run: `cd mobile && flutter test -j 1 test/features/notifications/notification_settings_screen_test.dart`
Expected: FAIL — không tìm thấy `notification_settings_screen.dart`.

- [ ] **Step 2: Màn cài đặt (kèm notifier)**

Tạo `mobile/lib/features/notifications/presentation/notification_settings_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../data/notifications_api.dart';
import '../domain/notification_models.dart';

class NotificationSettingsNotifier extends AsyncNotifier<NotificationSettings> {
  @override
  Future<NotificationSettings> build() => ref.watch(notificationsApiProvider).getSettings();

  /// Lạc quan: đổi công tắc ngay, rồi gọi API. Lỗi thì trả lại như cũ và ném để màn hình báo.
  Future<void> toggle(NotificationSettingItem item, bool enabled) async {
    final before = state.value;
    if (before == null || item.mandatory) return;
    final changed = item.withEnabled(enabled);
    state = AsyncData(before.replacing(changed));
    try {
      await ref.read(notificationsApiProvider).updateSetting(changed);
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
  }
}

final notificationSettingsProvider =
    AsyncNotifierProvider.autoDispose<NotificationSettingsNotifier, NotificationSettings>(
  NotificationSettingsNotifier.new,
);

/// Bật/tắt từng loại thông báo theo kênh. Loại bắt buộc (nhắc nợ) hiện bật và khoá — người dùng nên
/// thấy mình đang nhận gì, kể cả thứ không tắt được (spec Mục 9.1).
class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(notificationSettingsProvider);
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;

    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt thông báo')),
      body: AsyncValueView<NotificationSettings>(
        value: settings,
        onRetry: () => ref.invalidate(notificationSettingsProvider),
        data: (data) {
          if (data.channels.isEmpty) {
            return const EmptyStateView(
              message: 'Hiện chưa có kênh thông báo nào được bật',
              icon: Icons.notifications_off_outlined,
            );
          }
          return ListView(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text('Tắt một loại thì máy không báo nữa, nhưng thông báo vẫn nằm trong hộp thư.'),
              ),
              for (final channel in data.channels) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(channel.label, style: Theme.of(context).textTheme.titleSmall),
                ),
                for (final item in data.items.where((i) => i.channelKey == channel.key))
                  SwitchListTile(
                    key: ValueKey('setting-${item.channelKey}-${item.type}'),
                    title: Text(notificationTypeLabel(item.type)),
                    subtitle: item.mandatory ? const Text('Bắt buộc — không thể tắt') : null,
                    value: item.enabled,
                    onChanged: item.mandatory || offline ? null : (value) => _toggle(context, ref, item, value),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref, NotificationSettingItem item, bool value) async {
    try {
      await ref.read(notificationSettingsProvider.notifier).toggle(item, value);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(userMessage(error))));
      }
    }
  }
}
```

- [ ] **Step 3: Đăng ký route**

Trong `mobile/lib/core/router/app_router.dart`:

1. Thêm import: `import '../../features/notifications/presentation/notification_settings_screen.dart';`
2. Ngay sau route `notifications` (thêm ở Task 5), thêm:

```dart
      // ── Cài đặt thông báo (ngoài shell, có nút quay lại) ──
      GoRoute(
        path: AppRoute.notificationSettings,
        name: 'notification-settings',
        builder: (context, state) => const NotificationSettingsScreen(),
      ),

```

- [ ] **Step 4: Chạy, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/notifications/notification_settings_screen_test.dart`
Expected: PASS, 6 test.

- [ ] **Step 5: Thay công tắc cũ trong Hồ sơ — test trước**

Trong `mobile/test/features/profile/profile_screen_test.dart`, thêm test (dùng các import đã thêm ở Task 6):

```dart
    testWidgets('dòng "Thông báo" mở màn cài đặt thông báo, không còn là công tắc cục bộ', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const ProfileScreen()),
        GoRoute(path: '/notification-settings', builder: (_, __) => const Text('CÀI ĐẶT THÔNG BÁO')),
      ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(FakePayoutAccountService()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Thông báo'));
      await tester.tap(find.text('Thông báo'));
      await tester.pumpAndSettle();

      expect(find.text('CÀI ĐẶT THÔNG BÁO'), findsOneWidget);
    });
```

Run: `cd mobile && flutter test -j 1 test/features/profile/profile_screen_test.dart`
Expected: FAIL ở test mới (bấm vào dòng chỉ bật/tắt công tắc, không điều hướng).

- [ ] **Step 6: Sửa Hồ sơ và gỡ trường cũ**

1. Trong `mobile/lib/features/profile/presentation/profile_screen.dart`, thay khối `_buildListTile(...)` có `title: 'Thông báo'` (đang có `trailing: Switch(value: profile.notificationsEnabled, ...)`) bằng:

```dart
                    _buildListTile(
                      icon: Icons.notifications_none_rounded,
                      iconBgColor: tileIconBg,
                      iconColor: tileIconColor,
                      title: 'Thông báo',
                      subtitle: 'Chọn loại thông báo muốn nhận',
                      titleColor: titleColor,
                      subtitleColor: subtitleColor,
                      onTap: () => context.push(AppRoute.notificationSettings),
                    ),
```

2. Trong `mobile/lib/features/profile/presentation/user_profile_notifier.dart`, xoá trọn phương thức `toggleNotifications` (từ `Future<void> toggleNotifications(bool value) async {` tới dấu `}` đóng của nó), và sửa chú thích của `_mergeServerData` từ `(dark mode, thông báo, tiền tệ, ngôn ngữ)` thành `(dark mode, tiền tệ, ngôn ngữ)`.

3. Trong `mobile/lib/features/profile/domain/user_profile.dart`, xoá **mọi** dòng chứa `notificationsEnabled` — 8 chỗ: tham số constructor, khai báo field, tham số `copyWith`, gán trong `copyWith`, khoá trong `toJson`, đọc trong `fromJson`, so sánh trong `==`, phần tử trong `Object.hash`. Hồ sơ cũ đã lưu trên máy còn khoá `notificationsEnabled` thì `fromJson` chỉ bỏ qua, không lỗi.

4. Trong `mobile/test/features/profile/user_profile_test.dart`, xoá ba dòng:

```dart
      notificationsEnabled: true,
```
```dart
      expect(restored.notificationsEnabled, sampleProfile.notificationsEnabled);
```
```dart
      expect(updated.notificationsEnabled, sampleProfile.notificationsEnabled);
```

5. Kiểm không còn sót:

```bash
cd mobile && grep -rn "notificationsEnabled\|toggleNotifications" lib test
```

Expected: không in gì.

- [ ] **Step 7: Chạy lại test Hồ sơ**

Run: `cd mobile && flutter test -j 1 test/features/profile`
Expected: PASS toàn bộ.

- [ ] **Step 8: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add mobile/lib/features/notifications/presentation/notification_settings_screen.dart mobile/lib/core/router/app_router.dart mobile/lib/features/profile mobile/test/features/notifications/notification_settings_screen_test.dart mobile/test/features/profile
git commit -m "feat(mobile): màn cài đặt thông báo theo loại; thay công tắc cục bộ cũ trong Hồ sơ"
```

---

### Task 8: Form broadcast trên màn quản trị

**Files:**
- Modify: `mobile/lib/features/admin/presentation/admin_screen.dart`
- Modify: `mobile/test/features/admin/admin_screen_test.dart`

**Interfaces:**
- Consumes: `NotificationsApi.broadcast`, `notificationsApiProvider`, `BroadcastResult` (Task 2); `FakeNotificationsApi` (Task 3).
- Produces: thẻ "Đẩy thông báo" có nút **Soạn**, mở dialog gửi thông báo hệ thống.

- [ ] **Step 1: Viết test (sẽ thất bại)**

Trong `mobile/test/features/admin/admin_screen_test.dart`:

1. Thêm import:

```dart
import 'package:group_expense/features/notifications/data/notifications_api.dart';
import 'package:group_expense/features/notifications/domain/notification_models.dart';

import '../../support/notification_fakes.dart';
```

2. Trong `main()`, thêm khai báo `late FakeNotificationsApi notificationsFake;` cạnh `late FakeBankRulesAdminService rulesFake;`, khởi tạo `notificationsFake = FakeNotificationsApi();` trong `setUp`, và thêm vào danh sách `overrides` của `pumpAdmin`:

```dart
          notificationsApiProvider.overrideWithValue(notificationsFake),
```

3. Thêm các test:

```dart
  testWidgets('đẩy thông báo: soạn và gửi → gọi API đúng nội dung, báo số người nhận thật', (tester) async {
    notificationsFake.broadcastResult = const BroadcastResult(inbox: 120, push: 80);
    await pumpAdmin(tester);

    await tester.ensureVisible(find.text('Soạn'));
    await tester.tap(find.text('Soạn'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Tiêu đề'), 'Bảo trì');
    await tester.enterText(find.widgetWithText(TextField, 'Nội dung'), 'Tối nay 2h sáng');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Gửi'));
    await tester.pumpAndSettle();

    expect(notificationsFake.broadcasts, [('Bảo trì', 'Tối nay 2h sáng')]);
    expect(find.text('Đã gửi tới 120 người dùng (80 người nhận thông báo đẩy)'), findsOneWidget);
  });

  testWidgets('đẩy thông báo: chưa nhập đủ tiêu đề và nội dung thì nút Gửi bị khoá', (tester) async {
    await pumpAdmin(tester);

    await tester.ensureVisible(find.text('Soạn'));
    await tester.tap(find.text('Soạn'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Tiêu đề'), 'Bảo trì');
    await tester.pump();

    final send = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Gửi'));
    expect(send.onPressed, isNull);
  });

  testWidgets('đẩy thông báo: API lỗi → dialog vẫn mở để gửi lại, có báo lỗi', (tester) async {
    notificationsFake.failWith = Exception('mất mạng');
    await pumpAdmin(tester);

    await tester.ensureVisible(find.text('Soạn'));
    await tester.tap(find.text('Soạn'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Tiêu đề'), 'Bảo trì');
    await tester.enterText(find.widgetWithText(TextField, 'Nội dung'), 'Tối nay');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Gửi'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, 'Gửi'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('đẩy thông báo: mất mạng thì nút Soạn bị khoá', (tester) async {
    await pumpAdmin(tester, offline: true);

    final compose = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Soạn'));
    expect(compose.onPressed, isNull);
  });
```

Run: `cd mobile && flutter test -j 1 test/features/admin/admin_screen_test.dart`
Expected: FAIL ở 4 test mới (không có nút "Soạn"). Test cũ `'liệt kê mọi kênh kể cả đang tắt, kèm hai khối đang phát triển'` vẫn qua vì thẻ mới giữ tiêu đề "Đẩy thông báo".

- [ ] **Step 2: Thay thẻ "đang phát triển" bằng thẻ broadcast**

Trong `mobile/lib/features/admin/presentation/admin_screen.dart`:

1. Thêm import:

```dart
import '../../notifications/data/notifications_api.dart';
import '../../notifications/domain/notification_models.dart';
```

2. Đổi dòng:

```dart
          const _ComingSoonCard(title: 'Đẩy thông báo', icon: Icons.notifications_active_outlined),
```

thành:

```dart
          _BroadcastCard(offline: offline),
```

3. Kiểm `_ComingSoonCard` còn được dùng ở đâu không:

```bash
cd mobile && grep -n "_ComingSoonCard(" lib/features/admin/presentation/admin_screen.dart
```

Nếu chỉ còn dòng khai báo constructor của chính lớp đó, **xoá trọn lớp `_ComingSoonCard`** (từ `class _ComingSoonCard extends StatelessWidget {` tới dấu `}` đóng lớp) để không để lại mã chết.

4. Thêm vào cuối file:

```dart
/// Gửi thông báo hệ thống tới mọi người dùng đang hoạt động (spec Mục 9.2). Thay khối "đang phát triển".
class _BroadcastCard extends StatelessWidget {
  const _BroadcastCard({required this.offline});

  final bool offline;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.notifications_active_outlined),
        title: const Text('Đẩy thông báo'),
        subtitle: const Text('Gửi thông báo hệ thống tới mọi người dùng'),
        trailing: FilledButton(
          onPressed: offline ? null : () => _compose(context),
          child: const Text('Soạn'),
        ),
      ),
    );
  }

  Future<void> _compose(BuildContext context) async {
    final result = await showDialog<BroadcastResult>(context: context, builder: (_) => const _BroadcastDialog());
    if (result == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Đã gửi tới ${result.inbox} người dùng (${result.push} người nhận thông báo đẩy)'),
    ));
  }
}

class _BroadcastDialog extends ConsumerStatefulWidget {
  const _BroadcastDialog();

  @override
  ConsumerState<_BroadcastDialog> createState() => _BroadcastDialogState();
}

class _BroadcastDialogState extends ConsumerState<_BroadcastDialog> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _sending = false;

  bool get _canSend => !_sending && _title.text.trim().isNotEmpty && _body.text.trim().isNotEmpty;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    // Khoá nút ngay từ cú bấm đầu: bấm hai lần là ra hai đợt thông báo (spec Mục 9.2 — chống trùng bằng
    // cách khoá nút, không xây Idempotency-Key cho một thao tác thủ công hiếm).
    setState(() => _sending = true);
    try {
      final result = await ref
          .read(notificationsApiProvider)
          .broadcast(title: _title.text.trim(), body: _body.text.trim());
      if (mounted) Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(userMessage(error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Thông báo hệ thống'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'Tiêu đề'),
            maxLength: 200,
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            controller: _body,
            decoration: const InputDecoration(labelText: 'Nội dung'),
            maxLength: 2000,
            minLines: 3,
            maxLines: 6,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('Huỷ'),
        ),
        FilledButton(
          onPressed: _canSend ? _send : null,
          child: const Text('Gửi'),
        ),
      ],
    );
  }
}
```

- [ ] **Step 3: Chạy lại, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/admin/admin_screen_test.dart`
Expected: PASS toàn bộ (test cũ + 4 test mới).

- [ ] **Step 4: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add mobile/lib/features/admin/presentation/admin_screen.dart mobile/test/features/admin/admin_screen_test.dart
git commit -m "feat(mobile): form đẩy thông báo hệ thống trên màn quản trị"
```

---

### Task 9: Nghiệm thu

**Files:** không tạo file mới.

- [ ] **Step 1: Phân tích tĩnh**

Run: `cd mobile && flutter analyze`
Expected: `No issues found!`. Lỗi `use_build_context_synchronously` nghĩa là thiếu kiểm `context.mounted` sau một `await` — sửa ở chỗ đó, không tắt rule.

- [ ] **Step 2: Toàn bộ test mobile**

Run: `cd mobile && flutter test -j 1`
Expected: PASS toàn bộ, 0 fail.

- [ ] **Step 3: Backend vẫn xanh sau Task 1**

```bash
cd backend && npm test && npm run test:integration
```

Expected: PASS toàn bộ.

- [ ] **Step 4: Kiểm trên máy thật (người dùng làm — cần thiết bị Android và credential Firebase)**

Điều kiện: backend chạy với `FIREBASE_SERVICE_ACCOUNT_JSON` thật (cùng dự án Firebase với `mobile/android/app/google-services.json`); hai tài khoản A, B cùng một nhóm; app cài trên máy Android 13+.

| # | Thao tác | Kỳ vọng |
|---|---|---|
| 1 | B đăng nhập lần đầu | Hệ điều hành hỏi quyền thông báo; đồng ý xong thì `device_tokens` có một dòng của B |
| 2 | A tạo khoản chi chia cho B; máy B đang ở màn hình chính của điện thoại (app nền) | Khay hệ thống hiện "Khoản chi mới" |
| 3 | B bấm vào thông báo đó | App mở thẳng màn nhóm; chuông Home không còn tính thông báo này |
| 4 | A sửa khoản chi; B đang mở app | Banner trong app kèm nút "Xem"; huy hiệu chuông tăng lên 1 |
| 5 | B vào Hồ sơ → Thông báo → tắt "Khoản chi được sửa"; A sửa tiếp | Máy B không kêu; tin vẫn có trong hộp thư |
| 6 | B thử tắt "Nhắc nợ" | Công tắc bị khoá, có chú thích "Bắt buộc — không thể tắt" |
| 7 | B đăng xuất rồi A tạo khoản chi | Máy B không nhận gì; dòng token của B đã biến mất khỏi `device_tokens` |
| 8 | Admin gửi broadcast | SnackBar báo đúng số người; máy B nhận "Thông báo hệ thống" |

- [ ] **Step 5: Báo cáo cuối cho người dùng**

Nêu rõ: số test đã chạy và kết quả thật; các bước ở bảng trên đã hoặc **chưa** kiểm trên máy thật; cảnh báo rằng app xin quyền thông báo ngay sau khi đăng nhập trên Android 13+.

---

## Self-Review

**1. Phủ spec (Mục 12 + Mục 9).**

| Yêu cầu | Task |
|---|---|
| Thêm `firebase_messaging` | 3 |
| Đăng ký token sau đăng nhập và khi token xoay vòng | 3, 6 (`ref.listen(authStatusProvider)`) |
| Xoá token khi đăng xuất | 3, 6 (trước `signOut`, có test thứ tự) |
| Chuông + huy hiệu | 4 |
| Màn hộp thư, phân trang con trỏ | 5 |
| Chỉ đánh dấu đã đọc khi chủ động bấm | 5 (dòng, "Đọc tất cả"), 6 (bấm thông báo khay; banner thì KHÔNG) |
| Mục cài đặt thông báo trong Hồ sơ; nhắc nợ bật + khoá | 7 |
| Deep link qua `go_router` | 2 (`routeForNotification`), 5, 6 |
| Đang mở app: banner trong app, không thêm `flutter_local_notifications` | 6 |
| Gỡ placeholder "Đẩy thông báo" (spec hệ thống Mục 7.10) | 8 |
| Bấm thông báo khay đánh dấu đúng dòng | 1 (backend gửi `notificationId`), 6 |

Chủ ý không làm (đã nêu ở "Phạm vi"): iOS, web, nút "Nhắc nợ", quản lý kênh trên mobile.

**2. Quét placeholder.** Không có "TBD/TODO/xử lý sau"; mọi bước mã đều có khối mã đầy đủ. Hai chỗ có điều kiện được kiểm bằng lệnh cụ thể: quyền `POST_NOTIFICATIONS` của plugin (Task 3 bước 1) và việc `_ComingSoonCard` còn dùng hay không (Task 8 bước 2.3).

**3. Nhất quán kiểu.** Đã đối chiếu giữa các task: `NotificationsApi` (9 phương thức ở Task 2, được `FakeNotificationsApi` cài đủ ở Task 3); `PushMessagingClient` (6 thành viên, `FakePushClient` cài đủ); `PushRegistrar.register/unregister`; `PushEventHandler(api, navigate, showBanner, refresh)`; `unreadCountProvider`, `notificationInboxProvider`, `notificationSettingsProvider`, `pushRegistrarProvider`, `pushEventsProvider`, `scaffoldMessengerKeyProvider`; `AppRoute.notifications`, `AppRoute.notificationSettings`; khoá widget `unread-dot-<id>`, `setting-<channel>-<type>`.

**4. Điều plan này quyết mà spec chưa nói** — người dùng nên biết:
- Task backend (Task 1): gói tin FCM mang thêm `notificationId`.
- Thông báo không có màn đích, khi bấm từ khay, sẽ mở **hộp thư**.
- App xin quyền thông báo ngay sau khi có phiên. Người dùng từ chối thì **không** gửi token lên server, vì gửi cũng vô ích.
- Đăng xuất kiểu "phiên hết hạn tự động" (interceptor xoá token khi refresh hỏng) **không** huỷ được token FCM, vì không còn JWT. Máy đó vẫn nhận push của tài khoản cũ cho tới khi có người đăng nhập lại; ràng buộc `UNIQUE (token)` sẽ chuyển token sang tài khoản mới.
