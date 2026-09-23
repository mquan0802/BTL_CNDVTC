import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/profile/data/profile_storage.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/profile_screen.dart';

class FakeProfileStorage implements ProfileStorage {
  UserProfile? _profile = const UserProfile(
    id: 'test_id',
    name: 'Nguyễn Văn A',
    email: 'dtu0707@gmail.com',
    phone: '0987654321',
  );

  @override
  Future<UserProfile?> readProfile() async => _profile;

  @override
  Future<void> saveProfile(UserProfile profile) async {
    _profile = profile;
  }

  @override
  Future<void> clear() async {
    _profile = null;
  }
}

void main() {
  group('ProfileScreen Widget Tests', () {
    testWidgets('renders all profile sections and user information', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
          ],
          child: const MaterialApp(
            home: ProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Header User Info
      expect(find.text('Hồ sơ cá nhân'), findsOneWidget);
      expect(find.text('Nguyễn Văn A'), findsOneWidget);
      expect(find.textContaining('dtu0707@gmail.com'), findsOneWidget);
      expect(find.text('Chỉnh sửa hồ sơ'), findsOneWidget);

      // Verify Options and Sections
      expect(find.text('Đổi mật khẩu'), findsOneWidget);
      expect(find.text('Tiền tệ mặc định'), findsOneWidget);
      expect(find.text('Chế độ tối/sáng'), findsOneWidget);
      expect(find.text('Thông báo'), findsOneWidget);
      expect(find.text('Ngôn ngữ'), findsOneWidget);
      expect(find.text('Trợ giúp'), findsOneWidget);
      expect(find.text('Điều khoản'), findsOneWidget);
      expect(find.text('Đăng xuất'), findsOneWidget);
    });

    testWidgets('toggles dark mode switch when tapped', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
          ],
          child: const MaterialApp(
            home: ProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      final switches = find.byType(Switch);
      expect(switches, findsNWidgets(2));

      // Tap dark mode switch
      await tester.tap(switches.first);
      await tester.pumpAndSettle();

      expect(find.text('Giao diện tối đang bật'), findsOneWidget);
    });

    testWidgets('opens edit profile dialog when edit button is pressed', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
          ],
          child: const MaterialApp(
            home: ProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.tap(find.text('Chỉnh sửa hồ sơ'));
      await tester.pumpAndSettle();

      expect(find.text('Chỉnh sửa hồ sơ'), findsWidgets);
      expect(find.text('Họ và tên'), findsOneWidget);
      expect(find.text('Số điện thoại'), findsOneWidget);
      expect(find.text('Lưu'), findsOneWidget);
    });

    testWidgets('shows logout confirmation dialog when logout is clicked', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
          ],
          child: const MaterialApp(
            home: ProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Đăng xuất'));
      await tester.tap(find.text('Đăng xuất'));
      await tester.pumpAndSettle();

      expect(find.text('Xác nhận đăng xuất'), findsOneWidget);
      expect(
        find.text('Bạn có chắc chắn muốn thoát khỏi phiên đăng nhập hiện tại không?'),
        findsOneWidget,
      );
    });
  });
}
