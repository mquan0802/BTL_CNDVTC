import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/features/notifications/data/notifications_api.dart';
import 'package:group_expense/features/notifications/domain/notification_models.dart';
import 'package:group_expense/features/notifications/presentation/notifications_screen.dart';

import '../../support/notification_fakes.dart';

void main() {
  late FakeNotificationsApi api;

  Future<void> pumpInbox(WidgetTester tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const NotificationsScreen()),
      GoRoute(path: '/groups/:id', builder: (_, state) => Scaffold(body: Text('NHÓM ${state.pathParameters['id']}'))),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [notificationsApiProvider.overrideWithValue(api)],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
  }

  setUp(() => api = FakeNotificationsApi());

  testWidgets('hiện danh sách; thông báo chưa đọc có chấm, đã đọc thì không', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1'), notification('n2', read: true)], nextCursor: null),
    };
    await pumpInbox(tester);

    expect(find.text('Tiêu đề n1'), findsOneWidget);
    expect(find.text('Tiêu đề n2'), findsOneWidget);
    expect(find.byKey(const ValueKey('unread-dot-n1')), findsOneWidget);
    expect(find.byKey(const ValueKey('unread-dot-n2')), findsNothing);
  });

  testWidgets('bấm thông báo chưa đọc → đánh dấu đã đọc rồi mở nhóm', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1', data: {'groupId': 'g1'})], nextCursor: null),
    };
    await pumpInbox(tester);

    await tester.tap(find.text('Tiêu đề n1'));
    await tester.pumpAndSettle();

    expect(api.markedRead, ['n1']);
    expect(find.text('NHÓM g1'), findsOneWidget);
  });

  testWidgets('thông báo không có màn đích (lời mời kết bạn) → chỉ đánh dấu đã đọc, ở lại hộp thư', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1', type: 'FRIEND_REQUEST')], nextCursor: null),
    };
    await pumpInbox(tester);

    await tester.tap(find.text('Tiêu đề n1'));
    await tester.pumpAndSettle();

    expect(api.markedRead, ['n1']);
    expect(find.byKey(const ValueKey('unread-dot-n1')), findsNothing);
    expect(find.text('Tiêu đề n1'), findsOneWidget);
  });

  testWidgets('bấm thông báo đã đọc → không gọi đánh dấu lần nữa', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1', read: true)], nextCursor: null),
    };
    await pumpInbox(tester);

    await tester.tap(find.text('Tiêu đề n1'));
    await tester.pumpAndSettle();

    expect(api.markedRead, isEmpty);
  });

  testWidgets('đánh dấu đã đọc lỗi → chấm hiện lại và báo lỗi', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1')], nextCursor: null),
    };
    api.failWith = Exception('mất mạng');
    await pumpInbox(tester);

    await tester.tap(find.text('Tiêu đề n1'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('unread-dot-n1')), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('mất mạng: bấm thông báo vẫn mở nhóm, đánh dấu lỗi chỉ báo SnackBar', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1', data: {'groupId': 'g1'})], nextCursor: null),
    };
    api.failWith = Exception('mất mạng');
    await pumpInbox(tester);

    await tester.tap(find.text('Tiêu đề n1'));
    await tester.pumpAndSettle();

    expect(find.text('NHÓM g1'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('"Đọc tất cả" → gọi API một lần, mọi chấm biến mất', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1'), notification('n2')], nextCursor: null),
    };
    await pumpInbox(tester);

    await tester.tap(find.text('Đọc tất cả'));
    await tester.pumpAndSettle();

    expect(api.markAllReadCalls, 1);
    expect(find.byKey(const ValueKey('unread-dot-n1')), findsNothing);
    expect(find.byKey(const ValueKey('unread-dot-n2')), findsNothing);
  });

  testWidgets('không có gì chưa đọc → nút "Đọc tất cả" bị khoá', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1', read: true)], nextCursor: null),
    };
    await pumpInbox(tester);

    final button = tester.widget<TextButton>(find.widgetWithText(TextButton, 'Đọc tất cả'));
    expect(button.onPressed, isNull);
  });

  testWidgets('lọc "Chưa đọc" chỉ còn thông báo chưa đọc; "Tất cả" hiện lại đủ', (tester) async {
    api.unread = 1;
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1'), notification('n2', read: true)], nextCursor: null),
    };
    await pumpInbox(tester);

    await tester.tap(find.text('Chưa đọc'));
    await tester.pumpAndSettle();
    expect(find.text('Tiêu đề n1'), findsOneWidget);
    expect(find.text('Tiêu đề n2'), findsNothing);

    await tester.tap(find.text('Tất cả'));
    await tester.pumpAndSettle();
    expect(find.text('Tiêu đề n2'), findsOneWidget);
  });

  testWidgets('hộp thư rỗng → câu báo rõ ràng', (tester) async {
    await pumpInbox(tester);

    expect(find.text('Chưa có thông báo nào'), findsOneWidget);
  });

  testWidgets('"Tải thêm" nối trang sau vào cuối danh sách', (tester) async {
    api.pagesByCursor = {
      null: NotificationPage(items: [notification('n1')], nextCursor: 'c2'),
      'c2': NotificationPage(items: [notification('n2')], nextCursor: null),
    };
    await pumpInbox(tester);

    await tester.tap(find.text('Tải thêm'));
    await tester.pumpAndSettle();

    expect(api.listCursors, [null, 'c2']);
    expect(find.text('Tiêu đề n2'), findsOneWidget);
    expect(find.text('Tải thêm'), findsNothing);
  });
}
