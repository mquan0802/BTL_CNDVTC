import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/friends/data/friends_service.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/presentation/add_member_sheet.dart';

class FakeFriendsService implements FriendsService {
  FakeFriendsService(this.friends);
  final List<Friend> friends;

  @override
  Future<List<Friend>> getFriends() async => friends;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeGroupsService implements GroupsService {
  final added = <String>[];
  bool shouldFail = false;

  @override
  Future<void> addMember(String groupId, String userId) async {
    if (shouldFail) throw Exception('boom');
    added.add(userId);
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _friends = [
  Friend(id: 'u1', displayName: 'Hoài', avatarUrl: null),
  Friend(id: 'u2', displayName: 'Tú', avatarUrl: null),
];

void _noop() {}

void main() {
  late FakeFriendsService friendsService;
  late FakeGroupsService groupsService;

  setUp(() {
    friendsService = FakeFriendsService(_friends);
    groupsService = FakeGroupsService();
  });

  Future<void> pumpSheet(
    WidgetTester tester, {
    Set<String> memberUserIds = const {},
    VoidCallback onMemberAdded = _noop,
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          friendsServiceProvider.overrideWithValue(friendsService),
          groupsServiceProvider.overrideWithValue(groupsService),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showAddMemberSheet(
                  context,
                  groupId: 'group-1',
                  memberUserIds: memberUserIds,
                  onMemberAdded: onMemberAdded,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('ẩn bạn bè đã ở trong nhóm, chỉ hiện người có thể mời', (tester) async {
    await pumpSheet(tester, memberUserIds: {'u1'});

    expect(find.text('Hoài'), findsNothing);
    expect(find.text('Tú'), findsOneWidget);
  });

  testWidgets('thêm thành công báo cho màn cha để làm mới danh sách thành viên', (tester) async {
    var notified = 0;
    await pumpSheet(tester, onMemberAdded: () => notified++);

    await tester.tap(find.widgetWithText(TextButton, 'Thêm').first);
    await tester.pumpAndSettle();

    expect(notified, 1);
  });

  testWidgets('bấm Thêm gọi addMember và đổi thành dấu tick', (tester) async {
    await pumpSheet(tester);

    await tester.tap(find.widgetWithText(TextButton, 'Thêm').first);
    await tester.pumpAndSettle();

    expect(groupsService.added, contains('u1'));
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
  });

  testWidgets('thêm thất bại thì báo lỗi qua snackbar, không đổi thành tick', (tester) async {
    groupsService.shouldFail = true;
    await pumpSheet(tester);

    await tester.tap(find.widgetWithText(TextButton, 'Thêm').first);
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
