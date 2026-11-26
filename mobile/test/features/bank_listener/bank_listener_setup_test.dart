import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/config/app_config.dart';
import 'package:group_expense/features/bank_listener/data/bank_listener_api.dart';
import 'package:group_expense/features/bank_listener/data/bank_listener_bridge.dart';
import 'package:group_expense/features/bank_listener/domain/bank_listener_setup.dart';

import 'fake_bank_listener.dart';

/// Máy đã có thiết bị, gắn tài khoản [linked], có thể đang chờ khôi phục vì [reason].
ListenerStatus _registered({Set<String> linked = const {'u'}, String? reason}) => ListenerStatus(
      supported: true,
      permissionGranted: true,
      deviceId: 'dev-1',
      linkedUserIds: linked,
      reRegisterReason: reason,
      channels: const {'PUSH'},
    );

ListenerDevice _device(String id) =>
    ListenerDevice(id: id, label: 'Máy', createdAt: DateTime(2026, 10, 28), lastUsedAt: null, revokedAt: null);

void main() {
  late FakeBankListenerBridge bridge;
  late FakeBankListenerApi api;
  late BankListenerSetup setup;

  setUp(() {
    bridge = FakeBankListenerBridge(
      const ListenerStatus(supported: true, permissionGranted: true, manufacturer: 'Xiaomi', model: 'Redmi Note 12'),
    );
    api = FakeBankListenerApi();
    setup = BankListenerSetup(bridge: bridge, api: api);
  });

  group('enable — bật cho tài khoản đang đăng nhập', () {
    test('máy chưa có thiết bị: đăng ký mới, giao secret cho Kotlin, gắn đúng mình, mặc định PUSH, xả hàng', () async {
      await setup.enable('u');

      expect(api.registeredLabels.single, 'Xiaomi Redmi Note 12');
      expect(bridge.savedRegistration, {
        'baseUrl': AppConfig.apiBaseUrl,
        'deviceId': 'dev-1',
        'deviceSecret': 'secret-1',
      });
      expect(bridge.linkedUsers, {'u'});
      expect(bridge.whitelistPackages, {'com.mbmobile'});
      expect(bridge.calls.last, 'flush');
      expect(api.revoked, isEmpty); // chưa có bản cũ nào để dọn
    });

    test('máy đã có thiết bị của tài khoản khác: GẮN THÊM bằng chữ ký máy, không đăng ký mới (Mục 12.2)', () async {
      bridge.current = _registered(linked: const {'u-khac'});

      await setup.enable('u');

      expect(api.registeredLabels, isEmpty);
      expect(api.linked.single, 'dev-1 sig-u');
      expect(bridge.linkedUsers, {'u-khac', 'u'});
      expect(bridge.whitelistChannels, {'PUSH'});
    });

    test('thiết bị đã bị thu hồi: người dùng tự bấm thì đăng ký thiết bị mới, dọn bản cũ', () async {
      bridge.current = _registered(reason: 'DEVICE_REVOKED');
      api.nextDeviceId = 'dev-2';

      await setup.enable('u');

      expect(api.registeredLabels, hasLength(1));
      expect(api.linked, isEmpty);
      expect(bridge.linkedUsers, {'u'});
      expect(api.revoked, ['dev-1']);
    });

    test('khoá chủ đổi (BAD_SIGNATURE): cấp lại khoá cho CHÍNH thiết bị, không đăng ký thêm bản trùng', () async {
      bridge.current = _registered(linked: const {'u', 'u-phu'}, reason: 'BAD_SIGNATURE');

      await setup.enable('u');

      expect(api.reissued, ['dev-1']);
      expect(api.registeredLabels, isEmpty);
      expect(api.revoked, isEmpty);
      expect(bridge.savedRegistration?['deviceId'], 'dev-1');
      expect(bridge.linkedUsers, containsAll(<String>{'u', 'u-phu'}));
    });

    test('BAD_SIGNATURE mà tài khoản này không được cấp lại (chưa gắn): đăng ký mới rồi thu hồi bản cũ', () async {
      bridge.current = _registered(linked: const {'u-khac'}, reason: 'BAD_SIGNATURE');
      api.reissueError = Exception('404');
      api.nextDeviceId = 'dev-2';

      await setup.enable('u');

      expect(api.registeredLabels, hasLength(1));
      expect(bridge.savedRegistration?['deviceId'], 'dev-2');
      expect(api.revoked, ['dev-1']);
    });
  });

  test('applyChannels chỉ đưa package của kênh được tick vào whitelist', () async {
    await setup.applyChannels({'PUSH', 'SMS'});

    expect(bridge.whitelistPackages, {'com.mbmobile', 'com.google.android.apps.messaging'});
  });

  test('applyChannels chuyển danh sách tiền tố mã tham chiếu xuống Kotlin', () async {
    api.prefixes = {'SPM', 'BTL'};

    await setup.applyChannels({'PUSH'});

    expect(bridge.refCodePrefixes, {'SPM', 'BTL'});
  });

  test('server chưa có endpoint tiền tố (hoặc lỗi): whitelist vẫn cập nhật, Kotlin giữ tiền tố đã lưu', () async {
    api.prefixesError = Exception('404');

    await setup.applyChannels({'PUSH'});

    expect(bridge.whitelistPackages, {'com.mbmobile'});
    expect(bridge.refCodePrefixes, isNull);
  });

  group('syncOnAppStart — tự khôi phục (Mục 12.4)', () {
    test('chưa đăng ký thì không làm gì', () async {
      await setup.syncOnAppStart('u');

      expect(bridge.calls, isEmpty);
    });

    test('BAD_SIGNATURE: xin cấp lại khoá cho CHÍNH thiết bị, giữ nguyên deviceId, rồi xả hàng', () async {
      bridge.current = _registered(linked: const {'u', 'u-phu'}, reason: 'BAD_SIGNATURE');
      api.devices = [_device('dev-1')];

      await setup.syncOnAppStart('u');

      expect(api.reissued, ['dev-1']);
      expect(api.registeredLabels, isEmpty);
      expect(bridge.savedRegistration?['deviceId'], 'dev-1');
      expect(bridge.savedRegistration?['deviceSecret'], 'secret-2');
      expect(bridge.calls.last, 'flush');
    });

    test('UNKNOWN_DEVICE: đăng ký thiết bị mới cho tài khoản đang đăng nhập', () async {
      bridge.current = _registered(linked: const {'u', 'u-phu'}, reason: 'UNKNOWN_DEVICE');
      api.devices = [_device('dev-1')]; // thiết bị vừa đăng ký mới

      await setup.syncOnAppStart('u');

      expect(api.registeredLabels, hasLength(1));
      expect(bridge.linkedUsers, {'u'});
    });

    test('DEVICE_REVOKED: KHÔNG tự đăng ký lại', () async {
      bridge.current = _registered(reason: 'DEVICE_REVOKED');

      await setup.syncOnAppStart('u');

      expect(api.registeredLabels, isEmpty);
      expect(api.reissued, isEmpty);
      expect(bridge.savedRegistration, isNull);
    });

    test('chưa biết tài khoản (đang tải hồ sơ) thì không khôi phục, vẫn làm mới whitelist và xả hàng', () async {
      bridge.current = _registered(reason: 'BAD_SIGNATURE');

      await setup.syncOnAppStart(null);

      expect(api.reissued, isEmpty);
      expect(bridge.calls, ['setWhitelist', 'flush']);
    });

    test('đối chiếu liên kết với server: server có mà máy chưa ghi → thêm; server không có → bỏ', () async {
      bridge.current = _registered(linked: const {'u-khac'});
      api.devices = [_device('dev-1')];
      await setup.syncOnAppStart('u');
      expect(bridge.linkedUsers, {'u-khac', 'u'});

      bridge.current = _registered(linked: const {'u', 'u-khac'});
      api.devices = const [];
      await setup.syncOnAppStart('u');
      expect(bridge.linkedUsers, {'u-khac'});
    });
  });

  group('linkOnLogin — tự gắn khi đăng nhập (Mục 12.2)', () {
    test('máy đã bật cho tài khoản khác: tự gắn tài khoản vừa đăng nhập bằng chữ ký máy', () async {
      bridge.current = _registered(linked: const {'u-khac'});
      api.devices = const []; // server: tài khoản này chưa gắn

      await setup.linkOnLogin('u');

      expect(api.linked.single, 'dev-1 sig-u');
      expect(bridge.linkedUsers, {'u-khac', 'u'});
    });

    test('server nói đã gắn rồi: không gắn lại, chỉ cập nhật danh sách trên máy nếu thiếu', () async {
      bridge.current = _registered(linked: const {'u-khac'});
      api.devices = [_device('dev-1')];

      await setup.linkOnLogin('u');

      expect(api.linked, isEmpty);
      expect(bridge.linkedUsers, {'u-khac', 'u'});
    });

    test('máy chưa bật tính năng: không làm gì (đăng nhập không tự bật)', () async {
      await setup.linkOnLogin('u');

      expect(api.linked, isEmpty);
      expect(api.registeredLabels, isEmpty);
    });

    test('thiết bị bị thu hồi: không tự gắn', () async {
      bridge.current = _registered(linked: const {'u-khac'}, reason: 'DEVICE_REVOKED');

      await setup.linkOnLogin('u');

      expect(api.linked, isEmpty);
    });

    test('mở app (syncOnAppStart) KHÔNG tự gắn — để nút Gỡ còn tác dụng', () async {
      bridge.current = _registered(linked: const {'u-khac'});
      api.devices = const [];

      await setup.syncOnAppStart('u');

      expect(api.linked, isEmpty);
    });
  });

  test('gỡ riêng tài khoản này khỏi máy', () async {
    bridge.current = _registered(linked: const {'u', 'u-khac'});

    await setup.unlink('u');

    expect(api.unlinked, ['dev-1']);
    expect(bridge.linkedUsers, {'u-khac'});
  });

  test('thu hồi chính máy này thì xoá luôn đăng ký bên Kotlin; máy khác thì không', () async {
    bridge.current = kActiveStatus;

    await setup.revokeDevice('dev-other');
    expect(bridge.calls, isNot(contains('clearRegistration')));

    await setup.revokeDevice('dev-1');
    expect(api.revoked, ['dev-other', 'dev-1']);
    expect(bridge.calls, contains('clearRegistration'));
  });
}
