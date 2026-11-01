import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/bank_listener/data/bank_listener_bridge.dart';
import 'package:group_expense/features/bank_listener/presentation/listener_hints.dart';

import 'fake_bank_listener.dart';

void main() {
  const off = ListenerStatus(supported: true, permissionGranted: false);
  const neverSeen = ListenerStatus(
    supported: true,
    permissionGranted: true,
    deviceId: 'dev-1',
    linkedUserIds: {'u'},
    currentUserId: 'u',
    channels: {'PUSH'},
  );
  const otherAccount = ListenerStatus(
    supported: true,
    permissionGranted: true,
    deviceId: 'dev-1',
    linkedUserIds: {'u-khac'},
    currentUserId: 'u',
    channels: {'PUSH'},
  );

  group('payerQrHint (spec Mục 9.5)', () {
    test('iOS: không nhắc gì — không có gì để bật', () {
      expect(payerQrHint(ListenerStatus.unsupported), isNull);
    });
    test('chưa bật: nói trước là sẽ phải bấm thủ công', () {
      expect(payerQrHint(off), contains('Chưa bật thông báo'));
    });
    test('đã bật nhưng máy chưa từng thấy thông báo ngân hàng: ca chuyển bằng máy khác (14b)', () {
      expect(payerQrHint(neverSeen), contains('chưa từng nhận thông báo ngân hàng'));
    });
    test('đã bật và từng thấy: im lặng', () {
      expect(payerQrHint(kActiveStatus), isNull);
    });
  });

  test('creditorHint chỉ hiện khi đang được nợ mà chưa bật', () {
    expect(creditorHint(off, owed: true), isNotNull);
    expect(creditorHint(off, owed: false), isNull);
    expect(creditorHint(kActiveStatus, owed: true), isNull);
    expect(creditorHint(ListenerStatus.unsupported, owed: true), isNull);
  });

  test('paymentProgressLabel đổi câu sau 2 phút (spec Mục 9.1b)', () {
    expect(paymentProgressLabel(const Duration(seconds: 119), 'Bình'), 'Đã ghi nhận chuyển khoản · đang xử lý');
    expect(paymentProgressLabel(const Duration(minutes: 2), 'Bình'), 'Đang chờ Bình xác nhận');
  });

  test('máy đang nghe cho tài khoản khác: nhắc như chưa bật, ô Hồ sơ mời gắn (Mục 12.2)', () {
    expect(otherAccount.active, isFalse);
    expect(payerQrHint(otherAccount), contains('Chưa bật thông báo'));
    expect(listenerTileSubtitle(otherAccount), contains('tài khoản khác'));
    expect(listenerTileSubtitle(kActiveStatus), startsWith('Đang bật'));
  });

  test('listenerResultLabel: lỗi parse chỉ người dùng sang đường thủ công; mã lạ giữ nguyên', () {
    expect(listenerResultLabel('STILL_RETRYING'), contains('vẫn tự thử lại'));
    expect(listenerResultLabel('PARSE_FAILED'), contains('xác nhận thủ công'));
    expect(listenerResultLabel('HTTP_418'), 'HTTP_418');
  });

  test('autostartGuide nhận diện hãng không phân biệt hoa thường', () {
    expect(autostartGuide('Xiaomi'), startsWith('Xiaomi'));
    expect(autostartGuide('OPPO'), startsWith('Oppo'));
    expect(autostartGuide('Google'), startsWith('Nếu máy'));
  });
}
