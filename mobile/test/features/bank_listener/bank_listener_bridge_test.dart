import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/bank_listener/data/bank_listener_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('vn.edu.hvnh.group_expense/bank_listener');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'signLink') {
        return {'deviceId': 'dev-1', 'timestamp': '1760600000', 'signature': 'ab' * 32};
      }
      if (call.method == 'readLog') {
        return [
          {
            'at': 1760600000000,
            'pkg': 'com.mbmobile',
            'refCode': 'BTL7K3M4X',
            'result': 'COMPLETED',
            'userIds': ['u-tra', 'u-nhan'],
          },
          // Dòng ghi trước Mục 12.2: không có userIds.
          {'at': 1760500000000, 'pkg': 'com.mbmobile', 'refCode': 'BTL0BGEB3', 'result': 'COMPLETED'},
        ];
      }
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('ListenerStatus.fromMap đọc đúng mọi trường Kotlin trả về', () {
    final s = ListenerStatus.fromMap({
      'permissionGranted': true,
      'deviceId': 'dev-1',
      'lastBankSeenAt': 1760600000000,
      'pendingCount': 2,
      'attentionCount': 1,
      'needsReRegister': false,
      'reRegisterReason': null,
      'linkedUserIds': ['u-1'],
      'clockSkew': true,
      'channels': ['PUSH', 'SMS'],
      'samplingUntil': 0,
      'manufacturer': 'Xiaomi',
      'model': 'Redmi Note 12',
    });

    expect(s.supported, isTrue);
    expect(s.registered, isTrue);
    expect(s.lastBankSeenAt, DateTime.fromMillisecondsSinceEpoch(1760600000000));
    expect(s.pendingCount, 2);
    expect(s.attentionCount, 1);
    expect(s.clockSkew, isTrue);
    expect(s.channels, {'PUSH', 'SMS'});
    expect(s.samplingUntil, isNull);
    expect(s.manufacturer, 'Xiaomi');
    expect(s.linkedUserIds, {'u-1'});
    // Chưa biết tài khoản hiện tại thì chưa coi là "đang nghe cho mình".
    expect(s.active, isFalse);
    expect(s.forUser('u-1').active, isTrue);
    expect(s.forUser('u-2').active, isFalse);
  });

  test('active = false khi thiếu quyền, chưa đăng ký, không kênh nào, đang chờ khôi phục, hoặc chưa gắn mình', () {
    const base = {
      'permissionGranted': true,
      'deviceId': 'dev-1',
      'channels': ['PUSH'],
      'linkedUserIds': ['u'],
    };
    ListenerStatus of(Map<String, Object?> m) => ListenerStatus.fromMap(m).forUser('u');
    expect(of(base).active, isTrue);
    expect(of({...base, 'permissionGranted': false}).active, isFalse);
    expect(of({...base, 'deviceId': null}).active, isFalse);
    expect(of({...base, 'channels': <String>[]}).active, isFalse);
    expect(of({...base, 'reRegisterReason': 'BAD_SIGNATURE'}).needsReRegister, isTrue);
    expect(of({...base, 'reRegisterReason': 'BAD_SIGNATURE'}).active, isFalse);
    expect(of({...base, 'linkedUserIds': ['u-khac']}).active, isFalse);
  });

  test('signLink trả bằng chứng do Kotlin ký', () async {
    final proof = await const BankListenerBridge().signLink('u-1');

    expect(calls.single.arguments, {'userId': 'u-1'});
    expect(proof.deviceId, 'dev-1');
    expect(proof.timestamp, '1760600000');
    expect(proof.signature, hasLength(64));
  });

  test('setWhitelist gửi danh sách qua kênh', () async {
    await const BankListenerBridge().setWhitelist(channels: {'PUSH'}, packages: {'com.mbmobile'});

    expect(calls.single.method, 'setWhitelist');
    expect(calls.single.arguments, {
      'channels': ['PUSH'],
      'packages': ['com.mbmobile'],
    });
  });

  test('readLog chuyển map Kotlin thành ListenerLogEntry', () async {
    final log = await const BankListenerBridge().readLog();

    expect(log.first.refCode, 'BTL7K3M4X');
    expect(log.first.result, 'COMPLETED');
    expect(log.first.at, DateTime.fromMillisecondsSinceEpoch(1760600000000));
    expect(log.first.userIds, {'u-tra', 'u-nhan'});
    expect(log.last.userIds, isEmpty);
  });

  test('status trên máy chạy test (không phải Android) trả unsupported, không gọi kênh', () async {
    final s = await const BankListenerBridge().status();

    expect(s.supported, isFalse);
    expect(calls, isEmpty);
  });
}
