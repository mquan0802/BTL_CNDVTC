import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/friends/data/friends_service.dart';
import 'package:group_expense/features/friends/presentation/friends_screen.dart';
import 'package:group_expense/features/notifications/presentation/unread_count_provider.dart';

import '../../support/screen_sizes.dart';

class _FakeFriends implements FriendsService {
  _FakeFriends([this.friends = const []]);
  final List<Friend> friends;

  @override
  Future<List<Friend>> getFriends() async => friends;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<void> openFriends(WidgetTester tester, List<Friend> friends) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          friendsServiceProvider.overrideWithValue(_FakeFriends(friends)),
          unreadCountProvider.overrideWith((ref) async => 0),
        ],
        child: const MaterialApp(home: FriendsScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('xếp A→Z theo tên bỏ dấu và hiện ngày kết bạn', (tester) async {
    await openFriends(tester, [
      const Friend(id: 'u1', displayName: 'Zoe', avatarUrl: null),
      Friend(id: 'u2', displayName: 'Đức', avatarUrl: null, friendDate: DateTime(2026, 10, 12)),
      const Friend(id: 'u3', displayName: 'An', avatarUrl: null),
    ]);

    double y(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(y('An'), lessThan(y('Đức')));
    expect(y('Đức'), lessThan(y('Zoe')));
    expect(find.text('Bạn bè từ 12/10/2026'), findsOneWidget);
  });

  testWidgets('chưa có bạn thì mời gửi link kết bạn', (tester) async {
    await openFriends(tester, const []);

    expect(find.text('Chưa có bạn bè nào'), findsOneWidget);
    expect(find.text('Mời bạn bè'), findsOneWidget);
  });

  testWidgets('chữ hệ thống phóng 150%: header kèm nút Mời bạn bè không tràn', (tester) async {
    useScreen(tester, const Size(360, 740), textScale: 1.5);

    await openFriends(tester, const [Friend(id: 'u1', displayName: 'An', avatarUrl: null)]);

    expect(find.text('An'), findsOneWidget);
  });

  testWidgets('máy 320px: header kèm nút Mời bạn bè không tràn', (tester) async {
    useScreen(tester, smallPhone);

    await openFriends(tester, const [Friend(id: 'u1', displayName: 'An', avatarUrl: null)]);

    expect(find.text('An'), findsOneWidget);
  });

  testWidgets('xoay ngang: danh sách trống không tràn, vẫn tới được nút Mời bạn bè', (tester) async {
    useScreen(tester, landscapePhone);

    await openFriends(tester, const []);
    await tester.ensureVisible(find.text('Mời bạn bè'));

    expect(find.text('Mời bạn bè').hitTestable(), findsOneWidget);
  });
}
