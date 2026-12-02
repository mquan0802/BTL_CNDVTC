import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/router/app_router.dart';
import 'package:group_expense/features/notifications/data/notifications_api.dart';
import 'package:group_expense/features/notifications/presentation/notification_bell.dart';

import '../../support/notification_fakes.dart';

void main() {
  late FakeNotificationsApi api;

  Future<void> pumpBell(WidgetTester tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Center(child: NotificationBell()))),
      GoRoute(
        path: AppRoute.notifications,
        builder: (_, __) => Scaffold(appBar: AppBar(), body: const Text('HỘP THƯ')),
      ),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [notificationsApiProvider.overrideWithValue(api)],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
  }

  setUp(() => api = FakeNotificationsApi());

  testWidgets('có thông báo chưa đọc → hiện số trên huy hiệu', (tester) async {
    api.unread = 3;
    await pumpBell(tester);

    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('không có thông báo chưa đọc → không hiện số', (tester) async {
    api.unread = 0;
    await pumpBell(tester);

    expect(find.text('0'), findsNothing);
  });

  testWidgets('trên 99 → hiện 99+', (tester) async {
    api.unread = 150;
    await pumpBell(tester);

    expect(find.text('99+'), findsOneWidget);
  });

  testWidgets('bấm chuông mở hộp thư; quay lại thì tải lại số chưa đọc', (tester) async {
    api.unread = 2;
    await pumpBell(tester);

    await tester.tap(find.byType(NotificationBell));
    await tester.pumpAndSettle();
    expect(find.text('HỘP THƯ'), findsOneWidget);

    api.unread = 0; // người dùng đã đọc hết trong hộp thư
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(api.unreadCountCalls, 2);
    expect(find.text('2'), findsNothing);
  });

  testWidgets('mất mạng rồi có mạng lại → tự đếm lại số chưa đọc', (tester) async {
    api.unread = 1;
    await pumpBell(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(NotificationBell)));

    api.unread = 4; // push tới trong lúc mất mạng
    container.read(networkStatusProvider.notifier).set(NetworkStatus.offline);
    await tester.pumpAndSettle();
    container.read(networkStatusProvider.notifier).set(NetworkStatus.online);
    await tester.pumpAndSettle();

    expect(find.text('4'), findsOneWidget);
  });
}
