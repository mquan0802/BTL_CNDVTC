import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/friends/data/friends_service.dart';
import 'package:group_expense/features/profile/data/profile_service.dart';
import 'package:group_expense/features/profile/data/profile_storage.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/profile_screen.dart';

class FakeProfileStorage implements ProfileStorage {
  UserProfile? _profile = const UserProfile(
    id: 'test_id',
    name: 'Nguyễn Văn A',
    email: 'dtu0707@gmail.com',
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

/// Fake để tránh gọi mạng thật trong widget test — trả về dữ liệu bất biến
/// khớp với FakeProfileStorage, mô phỏng phản hồi từ backend.
class FakeProfileService implements ProfileService {
  FakeProfileService({this.isAdmin = false});

  final bool isAdmin;

  @override
  Future<Map<String, dynamic>> getOwnProfile() async => {
        'id': 'test_id',
        'displayName': 'Nguyễn Văn A',
        'email': 'dtu0707@gmail.com',
        'avatarUrl': null,
        'isAdmin': isAdmin,
      };

  @override
  Future<Map<String, dynamic>> updateProfile({
    String? displayName,
    String? avatarUrl,
  }) async {
    return {
      'id': 'test_id',
      'displayName': displayName ?? 'Nguyễn Văn A',
      'email': 'dtu0707@gmail.com',
      'avatarUrl': avatarUrl,
    };
  }
}

/// Fake để tránh gọi mạng thật khi ProfileScreen tải số lượng bạn bè.
class FakeFriendsService implements FriendsService {
  @override
  Future<List<dynamic>> getFriends() async => const [];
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
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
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
      expect(find.textContaining('group_expense.app/u/'), findsOneWidget);
      expect(find.text('0 người bạn'), findsOneWidget);
      expect(find.text('Sao chép liên kết'), findsOneWidget);
      expect(find.text('Chia sẻ liên kết'), findsOneWidget);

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
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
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
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
          ],
          child: const MaterialApp(
            home: ProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.edit));
      await tester.pumpAndSettle();

      expect(find.text('Chỉnh sửa hồ sơ'), findsOneWidget);
      expect(find.text('Họ và tên'), findsOneWidget);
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
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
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

    testWidgets('ẩn mục Quản trị với người dùng thường', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Quản trị'), findsNothing);
    });

    testWidgets('hiện mục Quản trị khi server trả isAdmin = true', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService(isAdmin: true)),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Quản trị'), findsOneWidget);
    });
  });
}
