import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:group_expense/core/theme/app_theme.dart';
import 'package:group_expense/core/auth/auth_service.dart';
import 'package:group_expense/core/auth/token_storage.dart';
import 'package:group_expense/core/network/app_update.dart';
import 'package:group_expense/core/network/dio_client.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/features/app_settings/data/app_settings_service.dart';
import 'package:group_expense/features/app_settings/domain/app_settings.dart';
import 'package:group_expense/features/profile/data/profile_service.dart';
import 'package:group_expense/features/profile/data/profile_storage.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/main.dart';

import 'support/in_memory_local_store.dart';
import 'support/screen_sizes.dart';

class FakeTokenStorage implements TokenStorage {
  @override
  Future<String?> readAccessToken() async => null;

  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> save({
    required String accessToken,
    required String refreshToken,
  }) async {}

  @override
  Future<void> clear() async {}
}

void main() {
  testWidgets('Ứng dụng khởi động và hiển thị màn hình đăng nhập khi chưa xác thực', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(InMemoryLocalStore()),
          connectivityChangesProvider.overrideWithValue(const Stream<bool>.empty()),
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
        ],
        child: const GroupExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('Số điện thoại hoặc Email'), findsOneWidget);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(InMemoryLocalStore()),
          connectivityChangesProvider.overrideWithValue(const Stream<bool>.empty()),
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
        ],
        child: const GroupExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('điện thoại: chạm ra ngoài ô nhập thì bỏ focus (đóng bàn phím)', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    final field = tester.widget<EditableText>(find.byType(EditableText).first).focusNode;
    expect(field.hasFocus, isTrue);

    await tester.tapAt(const Offset(5, 300));
    await tester.pump();
    expect(field.hasFocus, isFalse);
  });

  testWidgets('tablet: nội dung app rộng tối đa 600 và căn giữa, không kéo dài hết màn', (tester) async {
    useScreen(tester, const Size(800, 1280));

    await pumpApp(tester);

    final page = tester.getRect(find.byType(Scaffold).first);
    expect(page.width, 600);
    expect(page.center.dx, 400);
  });

  testWidgets('điện thoại: nội dung app vẫn rộng hết màn', (tester) async {
    await pumpApp(tester);

    expect(tester.getSize(find.byType(Scaffold).first).width, 360);
  });

  testWidgets('chưa đăng nhập: khởi động app không gọi /users/me', (tester) async {
    final profile = _CountingProfileService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          localStoreProvider.overrideWithValue(InMemoryLocalStore()),
          connectivityChangesProvider.overrideWithValue(const Stream<bool>.empty()),
          profileServiceProvider.overrideWithValue(profile),
          profileStorageProvider.overrideWithValue(_EmptyProfileStorage()),
        ],
        child: const GroupExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(profile.calls, 0);
  });

  testWidgets('máy chủ đang bảo trì: mở app là chặn luôn, không lướt qua màn đăng nhập', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(InMemoryLocalStore()),
          connectivityChangesProvider.overrideWithValue(const Stream<bool>.empty()),
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          dioProvider.overrideWith((ref) => Dio()
            ..httpClientAdapter = _MaintenanceAdapter()
            ..interceptors.add(AppVersionInterceptor(
              (_) {},
              onMaintenance: (m) => ref.read(maintenanceProvider.notifier).set(m),
              buildNumber: '',
            ))),
        ],
        child: const GroupExpenseApp(),
      ),
    );

    // Khung hình đầu: đang hỏi máy chủ, chưa hiện màn đăng nhập.
    expect(find.text('Số điện thoại hoặc Email'), findsNothing);
    await tester.pumpAndSettle();

    expect(find.text('Ứng dụng đang bảo trì'), findsOneWidget);
    expect(find.text('Quay lại sau 22h'), findsOneWidget);
    expect(find.text('Số điện thoại hoặc Email'), findsNothing);
  });

  testWidgets('màn đăng nhập hiện tên app và dùng màu chủ đạo do admin cấu hình', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(InMemoryLocalStore()),
          connectivityChangesProvider.overrideWithValue(const Stream<bool>.empty()),
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          appSettingsServiceProvider.overrideWithValue(
            _FakeAppSettingsService(const AppSettings(appName: 'Chia Tiền', logoUrl: null, primaryColor: '#EC407A')),
          ),
        ],
        child: const GroupExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chia Tiền'), findsOneWidget);
    final theme = tester.widget<MaterialApp>(find.byType(MaterialApp)).theme!;
    expect(theme.colorScheme, AppTheme.light(const Color(0xFFEC407A)).colorScheme);
    // Khối tô màu dùng đúng màu admin cấu hình, không phải tông Material 3 đã hạ.
    expect(theme.extension<BrandColors>()!.fill, const Color(0xFFEC407A));
  });
}

/// Máy chủ giả đang bảo trì: mọi request nhận 503 MAINTENANCE như maintenanceMiddleware.
class _MaintenanceAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody.fromString(
        '{"errorCode":"MAINTENANCE","message":"Quay lại sau 22h"}',
        503,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
      );

  @override
  void close({bool force = false}) {}
}

class _FakeAppSettingsService implements AppSettingsService {
  _FakeAppSettingsService(this.settings);

  final AppSettings settings;

  @override
  Future<AppSettings> get() async => settings;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}


class _CountingProfileService implements ProfileService {
  int calls = 0;

  @override
  Future<Map<String, dynamic>> getOwnProfile() async {
    calls++;
    return {'id': 'u1', 'displayName': 'X', 'email': 'x@x', 'avatarUrl': null, 'isAdmin': false};
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyProfileStorage implements ProfileStorage {
  @override
  Future<UserProfile?> readProfile() async => null;

  @override
  Future<void> saveProfile(UserProfile profile) async {}

  @override
  Future<void> clear() async {}
}
