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

  test('phiên hết hạn: xoá token ngay trên máy (không cần JWT), không gọi API, ngừng nghe xoay vòng', () async {
    final r = registrar();
    await r.register();

    await r.discardOnSessionExpired();
    client.tokenRefresh.add('tok-2');
    await Future<void>.delayed(Duration.zero);

    expect(client.deleteTokenCalls, 1);
    expect(api.unregisteredTokens, isEmpty);
    expect(api.registeredTokens, [('tok-1', 'android')]);
  });

  test('phiên hết hạn trên nền tảng không có push → không làm gì', () async {
    await registrar(platform: null).discardOnSessionExpired();

    expect(client.deleteTokenCalls, 0);
  });

  test('phiên hết hạn mà xoá token trên máy lỗi → KHÔNG ném: vẫn phải về được màn đăng nhập', () async {
    client.deleteTokenFailWith = Exception('Firebase lỗi');

    await expectLater(registrar().discardOnSessionExpired(), completes);
  });

  test('unregister API lỗi → KHÔNG ném: đăng xuất phải luôn xong', () async {
    final r = registrar();
    await r.register();
    api.failWith = Exception('mất mạng');

    await expectLater(r.unregister(), completes);
  });

  test('unregister API lỗi (offline) → vẫn xoá token FCM trên máy để thôi nhận push của tài khoản cũ', () async {
    final r = registrar();
    await r.register();
    api.failWith = Exception('mất mạng');

    await r.unregister();

    expect(client.deleteTokenCalls, 1);
  });
}
