import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/auth/auth_service.dart';
import 'package:group_expense/core/router/app_router.dart';
import 'package:group_expense/features/app_settings/data/app_settings_service.dart';
import 'package:group_expense/features/app_settings/domain/app_settings.dart';
import 'package:group_expense/features/legal/presentation/legal_screen.dart';

void main() {
  testWidgets('hiển thị hai văn bản, dùng tên ứng dụng cấu hình và cuộn được', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentAppSettingsProvider.overrideWithValue(
            const AppSettings(
              appName: 'Chia Tiền Nhóm',
              logoUrl: null,
              primaryColor: '#4CAF50',
            ),
          ),
        ],
        child: const MaterialApp(home: LegalScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Điều khoản & quyền riêng tư'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Điều khoản dịch vụ'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Chính sách bảo mật'), findsOneWidget);
    expect(find.text('Chia Tiền Nhóm'), findsOneWidget);
    expect(find.textContaining('Cập nhật: 27/11/2026'), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, 'Chính sách bảo mật'));
    await tester.pumpAndSettle();

    final lastSection = find.text('8. Trẻ em, thay đổi và liên hệ');
    final listView = find.byType(ListView).last;
    for (var attempt = 0; attempt < 8 && lastSection.evaluate().isEmpty; attempt++) {
      await tester.drag(listView, const Offset(0, -900));
      await tester.pumpAndSettle();
    }
    expect(lastSection, findsOneWidget);
    expect(find.textContaining('Hồ sơ → Gửi phản hồi & đánh giá'), findsOneWidget);
  });

  testWidgets('mở tài liệu từ màn đăng nhập khi chưa xác thực', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(_UnauthenticatedAuthService()),
          currentAppSettingsProvider.overrideWithValue(AppSettings.defaults),
        ],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp.router(
            routerConfig: ref.watch(routerProvider),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Đăng nhập'), findsOneWidget);
    await tester.tap(find.text('Điều khoản dịch vụ & Chính sách bảo mật'));
    await tester.pumpAndSettle();

    expect(find.text('Điều khoản & quyền riêng tư'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Chính sách bảo mật'), findsOneWidget);
  });
}

class _UnauthenticatedAuthService implements AuthService {
  @override
  Future<AuthStatus> checkSession() async => AuthStatus.unauthenticated;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
