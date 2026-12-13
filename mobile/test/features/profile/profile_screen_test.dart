import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/auth/auth_service.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/friends/data/friends_service.dart';
import 'package:group_expense/features/notifications/push/push_registrar.dart';
import 'package:group_expense/features/profile/data/payout_account_service.dart';
import 'package:group_expense/features/profile/data/profile_service.dart';
import 'package:group_expense/features/profile/data/profile_storage.dart';
import 'package:group_expense/features/ekyc/data/identity_service.dart';
import 'package:group_expense/features/profile/domain/payout_account.dart';
import 'package:group_expense/features/profile/domain/theme_preference.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/profile_screen.dart';

import '../../support/in_memory_local_store.dart';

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
  Future<List<Friend>> getFriends() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Fake để tránh gọi mạng thật khi ProfileScreen tải tài khoản nhận tiền và
/// danh sách ngân hàng. `payoutAccount: null` mô phỏng người dùng chưa
/// thiết lập — đây là trạng thái mặc định khi tạo tài khoản mới.
class FakePayoutAccountService implements PayoutAccountService {
  FakePayoutAccountService({this.payoutAccount});

  PayoutAccount? payoutAccount;
  int upsertCallCount = 0;
  int getCallCount = 0;

  /// Giả máy chủ EK-02: đổi sang số khác mà không kèm token quét mặt thì trả 403 STEP_UP_REQUIRED.
  bool requireStepUp = false;

  /// Khác null thì getPayoutAccount ném lỗi này (giả mất mạng).
  Object? getError;

  @override
  Future<PayoutAccount?> getPayoutAccount() async {
    getCallCount++;
    if (getError != null) throw getError!;
    return payoutAccount;
  }

  @override
  Future<PayoutAccount> upsertPayoutAccount({
    required String bankCode,
    required String accountNumber,
    required String accountName,
    String? stepUpToken,
  }) async {
    upsertCallCount++;
    if (requireStepUp && stepUpToken == null && payoutAccount?.accountNumber != accountNumber) {
      throw DioException(
        requestOptions: RequestOptions(path: '/users/me/payout-account'),
        error: const ApiException(statusCode: 403, errorCode: 'STEP_UP_REQUIRED', message: 'Cần quét khuôn mặt'),
      );
    }
    payoutAccount = PayoutAccount(bankCode: bankCode, accountNumber: accountNumber, accountName: accountName);
    return payoutAccount!;
  }

  /// Ngân hàng có quy tắc thông báo đang bật — server chỉ trả những ngân hàng này.
  List<Bank> banks = const [
    Bank(code: 'MB', name: 'MB Bank'),
    Bank(code: 'VCB', name: 'Vietcombank'),
  ];

  @override
  Future<List<Bank>> getBanks() async => banks;
}

/// Fake eKYC: mặc định chưa xác minh, không gọi mạng.
const verifiedIdentity = IdentityStatus(
  isVerified: true,
  legalName: 'NGUYỄN VĂN AN',
  bankAccountName: 'NGUYEN VAN AN',
  verifiedAt: null,
  attemptsLeft: 4,
);

class FakeIdentityService implements IdentityService {
  FakeIdentityService({this.status = const IdentityStatus(isVerified: false, legalName: null, verifiedAt: null, attemptsLeft: 5)});

  IdentityStatus status;

  @override
  Future<IdentityStatus> getStatus() async => status;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
            localStoreProvider.overrideWithValue(InMemoryLocalStore()),
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(FakePayoutAccountService()),
            identityServiceProvider.overrideWithValue(FakeIdentityService()),
          ],
          child: const MaterialApp(
            home: ProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Header User Info
      expect(find.text('Hồ sơ'), findsOneWidget);
      expect(find.text('Nguyễn Văn A'), findsOneWidget);
      // Link dạng host/…/id là chuỗi kỹ thuật — không hiện; đã có nút sao chép / chia sẻ bên dưới.
      expect(find.textContaining('/…/test_id'), findsNothing);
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

    testWidgets('chọn giao diện Sáng/Tối/Theo hệ thống từ bảng chọn và lưu lại', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      final storage = FakeProfileStorage();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(InMemoryLocalStore()),
            profileStorageProvider.overrideWithValue(storage),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(FakePayoutAccountService()),
            identityServiceProvider.overrideWithValue(FakeIdentityService()),
          ],
          child: const MaterialApp(
            home: ProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Hồ sơ chưa từng chọn thì theo hệ thống.
      expect(find.text('Theo hệ thống'), findsOneWidget);

      await tester.tap(find.text('Chế độ tối/sáng'));
      await tester.pumpAndSettle();

      expect(find.text('Giao diện'), findsOneWidget);
      expect(find.text('Sáng'), findsOneWidget);
      expect(find.text('Tối'), findsOneWidget);
      // Một ở dòng trên màn Hồ sơ, một trong bảng chọn.
      expect(find.text('Theo hệ thống'), findsNWidgets(2));

      await tester.tap(find.text('Tối'));
      await tester.pumpAndSettle();

      expect(find.text('Giao diện'), findsNothing);
      expect(find.text('Tối'), findsOneWidget);
      expect((await storage.readProfile())?.themePreference, ThemePreference.dark);
    });

    testWidgets('opens edit profile dialog when edit button is pressed', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(InMemoryLocalStore()),
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(FakePayoutAccountService()),
            identityServiceProvider.overrideWithValue(FakeIdentityService()),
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

      // Xoá trắng tên (chỉ còn dấu cách): báo lỗi ngay dưới ô và khoá nút Lưu.
      await tester.enterText(find.widgetWithText(TextField, 'Họ và tên'), '   ');
      await tester.pump();
      expect(find.text('Vui lòng nhập họ và tên'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Lưu')).onPressed, isNull);

      await tester.enterText(find.widgetWithText(TextField, 'Họ và tên'), 'An');
      await tester.pump();
      expect(find.text('Vui lòng nhập họ và tên'), findsNothing);
      expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Lưu')).onPressed, isNotNull);
    });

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
            identityServiceProvider.overrideWithValue(FakeIdentityService()),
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
            localStoreProvider.overrideWithValue(InMemoryLocalStore()),
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(FakePayoutAccountService()),
            identityServiceProvider.overrideWithValue(FakeIdentityService()),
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

    testWidgets('shows logout confirmation dialog when logout is clicked', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(InMemoryLocalStore()),
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(FakePayoutAccountService()),
            identityServiceProvider.overrideWithValue(FakeIdentityService()),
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
            localStoreProvider.overrideWithValue(InMemoryLocalStore()),
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(FakePayoutAccountService()),
            identityServiceProvider.overrideWithValue(FakeIdentityService()),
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
            localStoreProvider.overrideWithValue(InMemoryLocalStore()),
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService(isAdmin: true)),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(FakePayoutAccountService()),
            identityServiceProvider.overrideWithValue(FakeIdentityService()),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Quản trị'), findsOneWidget);
    });

    testWidgets('hiện "Chưa thiết lập" khi chưa có tài khoản nhận tiền', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(InMemoryLocalStore()),
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(FakePayoutAccountService()),
            identityServiceProvider.overrideWithValue(FakeIdentityService()),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tài khoản nhận tiền'), findsOneWidget);
      expect(find.textContaining('Chưa thiết lập'), findsOneWidget);
    });

    testWidgets('hiện ngân hàng và 4 số cuối khi đã có tài khoản nhận tiền', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(InMemoryLocalStore()),
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(
              FakePayoutAccountService(
                payoutAccount: const PayoutAccount(
                  bankCode: 'MB',
                  accountNumber: '0123456789',
                  accountName: 'NGUYEN VAN A',
                ),
              ),
            ),
            identityServiceProvider.overrideWithValue(FakeIdentityService()),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('MB •• 6789'), findsOneWidget);
    });

    Future<InMemoryLocalStore> cachedVcb() async {
      final store = InMemoryLocalStore();
      await store.putAll(Boxes.apiCache, {
        'payout-account': {
          'savedAt': '2026-11-01T00:00:00.000',
          'account': const PayoutAccount(bankCode: 'VCB', accountNumber: '9999888877', accountName: 'A').toJson(),
        },
      });
      return store;
    }

    Future<void> pumpProfile(WidgetTester tester, InMemoryLocalStore store, FakePayoutAccountService service) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(store),
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(service),
            identityServiceProvider.overrideWithValue(FakeIdentityService()),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('số tài khoản đã đổi ở máy khác: kiểm với máy chủ, ghi đè bản lưu, không còn icon chưa đồng bộ',
        (tester) async {
      final store = await cachedVcb();
      final service = FakePayoutAccountService(
        payoutAccount: const PayoutAccount(bankCode: 'MB', accountNumber: '0123456789', accountName: 'A'),
      );

      await pumpProfile(tester, store, service);

      expect(service.getCallCount, 1);
      expect(find.textContaining('MB •• 6789'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_rounded), findsNothing);
      final saved = await store.get(Boxes.apiCache, 'payout-account');
      expect((saved!['account'] as Map)['accountNumber'], '0123456789');
    });

    testWidgets('mất mạng: hiện số trong bản lưu kèm icon chưa đồng bộ, không báo lỗi', (tester) async {
      final service = FakePayoutAccountService()..getError = Exception('offline');

      await pumpProfile(tester, await cachedVcb(), service);

      expect(find.textContaining('VCB •• 8877'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
      expect(find.textContaining('Không tải được'), findsNothing);
    });

    testWidgets('lưu tài khoản nhận tiền mới qua dialog', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final fakePayoutService = FakePayoutAccountService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(InMemoryLocalStore()),
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(fakePayoutService),
            identityServiceProvider.overrideWithValue(FakeIdentityService(status: verifiedIdentity)),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tài khoản nhận tiền'));
      await tester.pumpAndSettle();

      expect(find.text('Ngân hàng'), findsOneWidget);

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('MB Bank').last);
      await tester.pumpAndSettle();

      // `pump()` sau mỗi enterText: nút Lưu chỉ bật lại ở khung hình kế tiếp,
      // tap ngay không qua pump sẽ rơi vào đúng nút còn vô hiệu của khung cũ.
      await tester.enterText(find.widgetWithText(TextField, 'Số tài khoản'), '0123456789');
      await tester.pump();
      // Tên chủ tài khoản lấy theo CCCD, không cho gõ (EK-02).
      expect(find.text('NGUYEN VAN AN'), findsOneWidget);

      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      expect(fakePayoutService.upsertCallCount, 1);
      expect(fakePayoutService.payoutAccount?.accountName, 'NGUYEN VAN AN');
      expect(find.textContaining('MB •• 6789'), findsOneWidget);
    });

    Future<void> openPayoutDialog(
      WidgetTester tester,
      FakePayoutAccountService service, {
      IdentityStatus identity = verifiedIdentity,
    }) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(InMemoryLocalStore()),
            profileStorageProvider.overrideWithValue(FakeProfileStorage()),
            profileServiceProvider.overrideWithValue(FakeProfileService()),
            friendsServiceProvider.overrideWithValue(FakeFriendsService()),
            payoutAccountServiceProvider.overrideWithValue(service),
            identityServiceProvider.overrideWithValue(FakeIdentityService(status: identity)),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tài khoản nhận tiền'));
      await tester.pumpAndSettle();
    }

    testWidgets('chưa eKYC: báo cần xác minh, chặn Lưu', (tester) async {
      await openPayoutDialog(
        tester,
        FakePayoutAccountService(),
        identity: const IdentityStatus(isVerified: false, legalName: null, verifiedAt: null, attemptsLeft: 5),
      );

      expect(find.textContaining('Cần xác minh danh tính'), findsOneWidget);
      expect(find.text('Xác minh ngay'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Lưu')).onPressed, isNull);
    });

    testWidgets('đổi sang số khác: máy chủ đòi quét mặt thì mở hộp quét; huỷ quét thì không lưu', (tester) async {
      final service = FakePayoutAccountService(
        payoutAccount: const PayoutAccount(bankCode: 'MB', accountNumber: '0123456789', accountName: 'NGUYEN VAN AN'),
      )..requireStepUp = true;
      await openPayoutDialog(tester, service);

      await tester.enterText(find.widgetWithText(TextField, 'Số tài khoản'), '9999888877');
      await tester.pump();
      await tester.tap(find.text('Lưu'));
      // Nút Lưu đang quay vòng chờ hộp quét mặt nên không dùng pumpAndSettle.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Xác nhận bằng khuôn mặt'), findsOneWidget);
      expect(find.text('Quét khuôn mặt'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Hủy').last);
      await tester.pumpAndSettle();

      expect(find.text('Xác nhận bằng khuôn mặt'), findsNothing);
      expect(service.payoutAccount?.accountNumber, '0123456789');
      // Vẫn ở dialog để người dùng quét lại hoặc huỷ hẳn.
      expect(find.widgetWithText(FilledButton, 'Lưu'), findsOneWidget);
    });

    testWidgets('ngân hàng đang lưu không còn được cấu hình thì để trống, báo chọn lại, chặn Lưu', (tester) async {
      await openPayoutDialog(
        tester,
        FakePayoutAccountService(
          payoutAccount: const PayoutAccount(bankCode: 'TCB', accountNumber: '0123456789', accountName: 'A'),
        ),
      );

      expect(find.textContaining('Ngân hàng đang lưu (TCB)'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Lưu')).onPressed, isNull);
    });

    testWidgets('chưa ngân hàng nào được cấu hình thì báo, không có ô chọn', (tester) async {
      await openPayoutDialog(tester, FakePayoutAccountService()..banks = const []);

      expect(find.textContaining('Chưa có ngân hàng nào được cấu hình'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    });
  });
}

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

  @override
  Future<void> discardOnSessionExpired() async {}
}
