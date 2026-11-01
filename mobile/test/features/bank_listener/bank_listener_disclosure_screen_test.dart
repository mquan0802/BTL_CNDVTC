import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/bank_listener/data/bank_listener_api.dart';
import 'package:group_expense/features/bank_listener/data/bank_listener_bridge.dart';
import 'package:group_expense/features/bank_listener/presentation/bank_listener_disclosure_screen.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

import 'fake_bank_listener.dart';

class _FakeProfile extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u', name: 'An', email: 'a@x');
}

void main() {
  late FakeBankListenerBridge bridge;
  late FakeBankListenerApi api;
  bool? popped;

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bankListenerBridgeProvider.overrideWithValue(bridge),
          bankListenerApiProvider.overrideWithValue(api),
          userProfileNotifierProvider.overrideWith(() => _FakeProfile()),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => popped = await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => const BankListenerDisclosureScreen()),
              ),
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    bridge = FakeBankListenerBridge();
    api = FakeBankListenerApi();
    popped = null;
  });

  testWidgets('nói rõ chỉ thông báo mang mã của nhóm mới rời máy', (tester) async {
    await pump(tester);

    expect(find.textContaining('mã giao dịch của nhóm'), findsOneWidget);
    expect(find.textContaining('48 giờ'), findsOneWidget);
  });

  testWidgets('chưa có quyền: Đồng ý mở cài đặt hệ thống, chưa đăng ký gì', (tester) async {
    await pump(tester);

    await tester.tap(find.text('Đồng ý và mở cài đặt'));
    await tester.pumpAndSettle();

    expect(bridge.calls, ['openPermissionSettings']);
    expect(api.registeredLabels, isEmpty);
    expect(find.text('Tôi đã bật xong'), findsOneWidget);
  });

  testWidgets('quay lại mà chưa bật thì báo, không đăng ký', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Đồng ý và mở cài đặt'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tôi đã bật xong'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Chưa bật quyền'), findsOneWidget);
    expect(api.registeredLabels, isEmpty);
  });

  testWidgets('đã bật quyền: đăng ký thiết bị rồi đóng màn với true', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Đồng ý và mở cài đặt'));
    await tester.pumpAndSettle();
    bridge.current = const ListenerStatus(supported: true, permissionGranted: true);

    await tester.tap(find.text('Tôi đã bật xong'));
    await tester.pumpAndSettle();

    expect(api.registeredLabels, hasLength(1));
    expect(bridge.calls, containsAllInOrder(['saveRegistration', 'setLinkedUsers', 'setWhitelist', 'flush']));
    expect(bridge.linkedUsers, {'u'});
    expect(popped, isTrue);
  });
}
