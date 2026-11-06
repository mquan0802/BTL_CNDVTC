import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/features/bank_listener/data/bank_listener_api.dart';
import 'package:group_expense/features/bank_listener/data/bank_listener_bridge.dart';
import 'package:group_expense/features/bank_listener/presentation/bank_listener_screen.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

import '../../support/in_memory_local_store.dart';
import 'fake_bank_listener.dart';

class _FakeProfile extends UserProfileNotifier {
  _FakeProfile(this.isAdmin);

  final bool isAdmin;

  @override
  Future<UserProfile> build() async =>
      UserProfile(id: 'u', name: 'An', email: 'a@x', isAdmin: isAdmin);
}

void main() {
  late FakeBankListenerApi api;
  late InMemoryLocalStore store;

  Future<void> pump(WidgetTester tester, FakeBankListenerBridge bridge,
      {bool isAdmin = false}) async {
    api = FakeBankListenerApi();
    store = InMemoryLocalStore();
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bankListenerBridgeProvider.overrideWithValue(bridge),
          bankListenerApiProvider.overrideWithValue(api),
          localStoreProvider.overrideWithValue(store),
          userProfileNotifierProvider.overrideWith(() => _FakeProfile(isAdmin)),
        ],
        child: const MaterialApp(home: BankListenerScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('iOS: chỉ giải thích tính năng chỉ có trên Android',
      (tester) async {
    await pump(tester, FakeBankListenerBridge(ListenerStatus.unsupported));

    expect(find.textContaining('chỉ có trên Android'), findsOneWidget);
    expect(find.text('Bật tính năng'), findsNothing);
  });

  testWidgets('chưa bật thì có nút Bật tính năng', (tester) async {
    await pump(tester, FakeBankListenerBridge());

    expect(find.text('Bật tính năng'), findsOneWidget);
  });

  testWidgets('tick kênh Tin nhắn thì whitelist gồm package của PUSH và SMS',
      (tester) async {
    final bridge = FakeBankListenerBridge(kActiveStatus);
    await pump(tester, bridge);

    await tester.tap(find.text('Tin nhắn'));
    await tester.pumpAndSettle();

    expect(bridge.whitelistPackages,
        {'com.mbmobile', 'com.google.android.apps.messaging'});
  });

  testWidgets('dòng nhật ký lỗi parse chỉ sang đường thủ công', (tester) async {
    final bridge = FakeBankListenerBridge(kActiveStatus)
      ..log = [
        ListenerLogEntry(
            at: DateTime(2026, 10, 28),
            pkg: 'com.mbmobile',
            refCode: 'BTL7K3M4X',
            result: 'PARSE_FAILED',
            userIds: {'u', 'u-khac'}),
      ];
    await pump(tester, bridge);

    // "Nhật ký" thu gọn mặc định (thiết kế thân thiện hơn) — mở ra trước khi dò dòng log.
    await tester.tap(find.text('Nhật ký'));
    await tester.pumpAndSettle();

    expect(find.textContaining('xác nhận thủ công'), findsOneWidget);
  });

  testWidgets('nhật ký chỉ hiện dòng của tài khoản đang đăng nhập (Mục 12.2)', (tester) async {
    final bridge = FakeBankListenerBridge(kActiveStatus)
      ..log = [
        // Thanh toán giữa hai người khác dùng chung máy — tài khoản 'u' không liên quan.
        ListenerLogEntry(
            at: DateTime(2026, 10, 28),
            pkg: 'com.mbmobile',
            refCode: 'BTL0BGEB3',
            result: 'COMPLETED',
            userIds: {'u-khac', 'u-thu-ba'}),
        // Dòng cũ trước bản sửa: không biết của ai.
        ListenerLogEntry(at: DateTime(2026, 10, 27), pkg: 'com.mbmobile', refCode: 'BTLH8YWEA', result: 'COMPLETED'),
      ];
    await pump(tester, bridge);

    await tester.tap(find.text('Nhật ký'));
    await tester.pumpAndSettle();

    expect(find.textContaining('BTL0BGEB3'), findsNothing);
    expect(find.textContaining('BTLH8YWEA'), findsNothing);
    expect(find.text('Chưa có sự kiện nào.'), findsOneWidget);
  });

  testWidgets('người dùng thường không thấy chế độ hứng mẫu', (tester) async {
    await pump(tester, FakeBankListenerBridge(kActiveStatus));

    expect(find.text('Hứng mẫu 10 phút'), findsNothing);
  });

  testWidgets('admin bật hứng mẫu 10 phút', (tester) async {
    final bridge = FakeBankListenerBridge(kActiveStatus);
    await pump(tester, bridge, isAdmin: true);

    await tester.tap(find.text('Hứng mẫu 10 phút'));
    await tester.pumpAndSettle();

    expect(bridge.calls, contains('startSampling 10'));
  });

  ListenerStatus status({Set<String> linked = const {'u'}, String? reason}) =>
      ListenerStatus(
        supported: true,
        permissionGranted: true,
        deviceId: 'dev-1',
        linkedUserIds: linked,
        reRegisterReason: reason,
        channels: const {'PUSH'},
        lastBankSeenAt: DateTime(2026, 10, 1),
      );

  testWidgets(
      'máy đang nghe cho tài khoản khác: nút Gắn tài khoản này gắn thêm, không đăng ký mới (Mục 12.2)',
      (tester) async {
    final bridge = FakeBankListenerBridge(status(linked: const {'u-khac'}));
    await pump(tester, bridge);

    expect(find.textContaining('đang nghe cho tài khoản khác'), findsOneWidget);
    await tester.tap(find.text('Gắn tài khoản này'));
    await tester.pumpAndSettle();

    expect(api.linked, ['dev-1 sig-u']);
    expect(api.registeredLabels, isEmpty);
    expect(bridge.linkedUsers, {'u-khac', 'u'});
  });

  testWidgets('thiết bị bị thu hồi: chỉ có nút Đăng ký lại do người bấm',
      (tester) async {
    await pump(
        tester, FakeBankListenerBridge(status(reason: 'DEVICE_REVOKED')));

    expect(find.textContaining('đã bị thu hồi'), findsOneWidget);
    expect(find.text('Đăng ký lại'), findsOneWidget);
    expect(find.text('Khôi phục ngay'), findsNothing);
  });

  testWidgets(
      'chữ ký bị từ chối vì khoá đổi: báo đang tự khôi phục, có nút Khôi phục ngay',
      (tester) async {
    final bridge = FakeBankListenerBridge(status(reason: 'BAD_SIGNATURE'));
    await pump(tester, bridge);

    await tester.tap(find.text('Khôi phục ngay'));
    await tester.pumpAndSettle();

    expect(api.reissued, ['dev-1']);
  });

  testWidgets(
      'sự kiện quá 10 lần: báo vẫn tự thử lại, Gửi lại ngay bỏ qua giờ chờ',
      (tester) async {
    final bridge = FakeBankListenerBridge(kActiveStatus)
      ..pending = [
        PendingBankEvent(
          fingerprint: 'fp-1',
          pkg: 'com.mbmobile',
          postedAt: DateTime(2026, 10, 28),
          attempts: 10,
          needsAttention: true,
          refCode: 'BTL7K3M4X',
        ),
      ];
    await pump(tester, bridge);

    expect(find.textContaining('vẫn tự thử lại'), findsOneWidget);
    await tester.tap(find.text('Gửi lại ngay'));
    await tester.pumpAndSettle();

    expect(bridge.calls, contains('flush force'));
  });

  testWidgets('máy này: gỡ riêng tài khoản mình khỏi máy', (tester) async {
    final bridge =
        FakeBankListenerBridge(status(linked: const {'u', 'u-khac'}));
    await pump(tester, bridge);
    api.devices = [
      ListenerDevice(
          id: 'dev-1',
          label: 'Redmi',
          createdAt: DateTime(2026, 10, 1),
          lastUsedAt: null,
          revokedAt: null),
    ];
    await tester.tap(find.byTooltip('Làm mới'));
    await tester.pumpAndSettle();

    // "Thiết bị đã đăng ký" thu gọn mặc định (thiết kế thân thiện hơn) — mở ra trước khi thao tác.
    await tester.tap(find.text('Thiết bị đã đăng ký'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Tuỳ chọn thiết bị'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gỡ tài khoản này khỏi máy'));
    await tester.pumpAndSettle();

    expect(api.unlinked, ['dev-1']);
    expect(bridge.linkedUsers, {'u-khac'});
  });

  testWidgets('mất mạng: vẫn xem được danh sách thiết bị đã lưu, thao tác thu hồi bị chặn', (tester) async {
    final bridge = FakeBankListenerBridge(status(linked: const {'u'}));
    await pump(tester, bridge);
    api.devices = [
      ListenerDevice(id: 'dev-1', label: 'Redmi', createdAt: DateTime(2026, 10, 1), lastUsedAt: null, revokedAt: null),
    ];
    await tester.tap(find.byTooltip('Làm mới'));
    await tester.pumpAndSettle();

    // Mất mạng, tải lại thất bại → hiện bản đã lưu.
    api.devicesError = DioException(
      requestOptions: RequestOptions(path: '/'),
      error: ApiException.network('Không kết nối được máy chủ, kiểm tra lại đường truyền'),
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(BankListenerScreen)));
    container.read(deviceOnlineProvider.notifier).set(false);
    await tester.tap(find.byTooltip('Làm mới'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thiết bị đã đăng ký'));
    await tester.pumpAndSettle();

    expect(find.text('Redmi (máy này)'), findsOneWidget);
    expect(find.textContaining('Đang ngoại tuyến'), findsOneWidget);
    expect(tester.widget<PopupMenuButton<String>>(find.byType(PopupMenuButton<String>)).enabled, isFalse);
  });
}
