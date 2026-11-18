import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/friends/data/friends_service.dart';
import 'package:group_expense/features/friends/presentation/friends_screen.dart';
import 'package:group_expense/features/notifications/presentation/unread_count_provider.dart';

import '../../support/screen_sizes.dart';

class _FakeFriends implements FriendsService {
  _FakeFriends([
    this.friends = const [],
    List<FriendRequest> requests = const [],
    this.debtSummaries = const {},
  ]) : requests = [...requests];
  final List<Friend> friends;
  final List<FriendRequest> requests;
  final Map<String, FriendDebtSummary> debtSummaries;
  final accepted = <String>[];
  final declined = <String>[];
  final reminded = <String>[];

  @override
  Future<List<Friend>> getFriends() async => friends;

  @override
  Future<Map<String, FriendDebtSummary>> getDebtSummaries() async => debtSummaries;

  @override
  Future<List<FriendRequest>> getIncomingRequests() async => List.of(requests);

  @override
  Future<void> remindDebt(String friendId) async {
    reminded.add(friendId);
  }

  @override
  Future<void> acceptRequest(String requestId) async {
    accepted.add(requestId);
    requests.removeWhere((r) => r.id == requestId);
  }

  @override
  Future<void> declineRequest(String requestId) async {
    declined.add(requestId);
    requests.removeWhere((r) => r.id == requestId);
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<void> openFriends(WidgetTester tester, List<Friend> friends, {_FakeFriends? fake}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          friendsServiceProvider.overrideWithValue(fake ?? _FakeFriends(friends)),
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

  testWidgets('hiện nợ hai chiều và chỉ có nút nhắc khi bạn đang nợ mình', (tester) async {
    final fake = _FakeFriends(
      const [
        Friend(id: 'u1', displayName: 'An', avatarUrl: null),
        Friend(id: 'u2', displayName: 'Bình', avatarUrl: null),
      ],
      const [],
      {
        'u1': const FriendDebtSummary(
          friendId: 'u1',
          netAmount: '125000',
          sharedGroups: [SharedDebtGroup(id: 'g1', name: 'Nhóm 1')],
        ),
        'u2': const FriendDebtSummary(
          friendId: 'u2',
          netAmount: '-50000',
          sharedGroups: [SharedDebtGroup(id: 'g1', name: 'Nhóm 1'), SharedDebtGroup(id: 'g2', name: 'Nhóm 2')],
        ),
      },
    );
    await openFriends(tester, fake.friends, fake: fake);

    expect(find.text('Bạn ấy nợ bạn 125.000 đ'), findsOneWidget);
    expect(find.text('Bạn nợ bạn ấy 50.000 đ'), findsOneWidget);
    expect(find.text('Qua 2 nhóm chung'), findsOneWidget);
    expect(find.byTooltip('Nhắc nợ'), findsOneWidget);
    await tester.tap(find.byTooltip('Nhắc nợ'));
    await tester.pumpAndSettle();

    expect(fake.reminded, ['u1']);
    expect(find.text('Đã gửi lời nhắc trả nợ'), findsOneWidget);
    expect(find.byTooltip('Đã nhắc hôm nay'), findsOneWidget);
  });

  testWidgets('máy chủ báo đã nhắc hôm nay: mở lại màn vẫn hiện đã nhắc, không còn nút nhắc', (tester) async {
    final fake = _FakeFriends(
      const [Friend(id: 'u1', displayName: 'An', avatarUrl: null)],
      const [],
      {
        'u1': const FriendDebtSummary(
          friendId: 'u1',
          netAmount: '125000',
          sharedGroups: [SharedDebtGroup(id: 'g1', name: 'Nhóm 1')],
          remindedToday: true,
        ),
      },
    );
    await openFriends(tester, fake.friends, fake: fake);

    expect(find.byTooltip('Đã nhắc hôm nay'), findsOneWidget);
    expect(find.byTooltip('Nhắc nợ'), findsNothing);
  });

  FriendRequest request(String id, String name) =>
      FriendRequest(id: id, sender: Friend(id: 's-$id', displayName: name, avatarUrl: null));

  testWidgets('có lời mời kết bạn: chấp nhận thì rời danh sách lời mời', (tester) async {
    final fake = _FakeFriends(const [], [request('r1', 'An'), request('r2', 'Bình')]);
    await openFriends(tester, const [], fake: fake);

    expect(find.text('Lời mời kết bạn (2)'), findsOneWidget);
    expect(find.text('An muốn kết bạn'), findsOneWidget);

    await tester
        .tap(find.descendant(of: find.byKey(const ValueKey('friend-request-r1')), matching: find.text('Chấp nhận')));
    await tester.pumpAndSettle();

    expect(fake.accepted, ['r1']);
    expect(find.text('An muốn kết bạn'), findsNothing);
    expect(find.text('Lời mời kết bạn (1)'), findsOneWidget);
  });

  testWidgets('từ chối lời mời cuối cùng thì ẩn cả phần lời mời', (tester) async {
    final fake = _FakeFriends(const [], [request('r1', 'An')]);
    await openFriends(tester, const [], fake: fake);

    await tester.tap(find.byTooltip('Từ chối'));
    await tester.pumpAndSettle();

    expect(fake.declined, ['r1']);
    expect(find.textContaining('Lời mời kết bạn'), findsNothing);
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
