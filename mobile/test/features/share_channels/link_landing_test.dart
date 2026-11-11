import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/auth/auth_service.dart';
import 'package:group_expense/core/router/app_router.dart';
import 'package:group_expense/features/groups/data/group_invites_service.dart';
import 'package:group_expense/features/share_channels/presentation/link_landing_screens.dart';

/// Giống engine Android/iOS khi hệ điều hành mở app từ link: đẩy nguyên URI qua kênh flutter/navigation.
Future<void> _openDeepLink(WidgetTester tester, String url) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.navigation.name,
    SystemChannels.navigation.codec.encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': url, 'state': null}),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('chưa đăng nhập: link mời đưa sang đăng nhập và nhớ trang định mở', (tester) async {
    final container = ProviderContainer(overrides: [authServiceProvider.overrideWithValue(_SignedOutAuth())]);
    addTearDown(container.dispose);
    final router = container.read(routerProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: MaterialApp.router(routerConfig: router)),
    );
    await tester.pumpAndSettle();

    await _openDeepLink(tester, 'splitmate://app/invite/tok_1');

    final uri = router.routerDelegate.currentConfiguration.uri;
    expect(uri.path, AppRoute.login);
    expect(uri.queryParameters['from'], '/invite/tok_1');
  });

  testWidgets('mở link mời: xem trước nhóm rồi gửi yêu cầu tham gia', (tester) async {
    final invites = _FakeInvites();
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('trang chủ'))),
      GoRoute(path: '/invite/:token', builder: (_, s) => InviteLinkScreen(token: s.pathParameters['token']!)),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [groupInvitesServiceProvider.overrideWithValue(invites)],
      child: MaterialApp.router(routerConfig: router),
    ));

    await _openDeepLink(tester, 'splitmate://app/invite/tok_1');
    expect(find.text('Nhóm Đà Lạt'), findsOneWidget);
    expect(find.text('3 thành viên'), findsOneWidget);

    await tester.tap(find.text('Tham gia nhóm'));
    await tester.pumpAndSettle();

    expect(invites.accepted, 'tok_1');
    expect(find.text('Đã gửi yêu cầu vào nhóm — chờ trưởng nhóm duyệt'), findsOneWidget);
    expect(find.text('trang chủ'), findsOneWidget);
  });
}

class _SignedOutAuth implements AuthService {
  @override
  Future<AuthStatus> checkSession() async => AuthStatus.unauthenticated;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeInvites implements GroupInvitesService {
  String? accepted;

  @override
  Future<InvitePreview> previewInvite(String token) async =>
      const InvitePreview(groupName: 'Nhóm Đà Lạt', memberCount: 3);

  @override
  Future<String?> acceptInvite(String token) async {
    accepted = token;
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
