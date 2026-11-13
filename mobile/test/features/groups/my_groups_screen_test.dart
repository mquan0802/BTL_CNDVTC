import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/friends/data/friends_service.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/presentation/my_groups_screen.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';
import '../../support/screen_sizes.dart';

class _OfflineStatus extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.offline;
}

class _FakeFriends implements FriendsService {
  _FakeFriends([this.friends = const []]);
  final List<Friend> friends;

  @override
  Future<List<Friend>> getFriends() async => friends;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('mất mạng vẫn hiện danh sách nhóm đã lưu', (tester) async {
    final store = InMemoryLocalStore();
    await store.putAll(Boxes.groups, {
      Boxes.listKey: {
        'items': [
          const GroupSummary(id: 'g1', name: 'Nhóm đã lưu', avatarUrl: null, status: 'ACTIVE', myRole: 'OWNER').toJson(),
        ],
      },
    });
    final groups = FakeGroupsService()..listError = connectionError();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          groupsServiceProvider.overrideWithValue(groups),
          syncApiProvider.overrideWithValue(FakeSyncApi()..error = connectionError()),
          friendsServiceProvider.overrideWithValue(_FakeFriends()),
          networkStatusProvider.overrideWith(_OfflineStatus.new),
        ],
        child: const MaterialApp(home: MyGroupsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nhóm đã lưu'), findsOneWidget);
  });

  Future<void> openFriendsTab(WidgetTester tester, List<Friend> friends) async {
    final store = InMemoryLocalStore();
    await store.putAll(Boxes.groups, {
      Boxes.listKey: {'items': const []},
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          groupsServiceProvider.overrideWithValue(FakeGroupsService()..listError = connectionError()),
          syncApiProvider.overrideWithValue(FakeSyncApi()..error = connectionError()),
          friendsServiceProvider.overrideWithValue(_FakeFriends(friends)),
          networkStatusProvider.overrideWith(_OfflineStatus.new),
        ],
        child: const MaterialApp(home: MyGroupsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bạn bè'));
    await tester.pumpAndSettle();
  }

  testWidgets('tab Bạn bè xếp A→Z theo tên bỏ dấu và hiện ngày kết bạn', (tester) async {
    await openFriendsTab(tester, [
      const Friend(id: 'u1', displayName: 'Zoe', avatarUrl: null),
      Friend(id: 'u2', displayName: 'Đức', avatarUrl: null, friendDate: DateTime(2026, 10, 12)),
      const Friend(id: 'u3', displayName: 'An', avatarUrl: null),
    ]);

    double y(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(y('An'), lessThan(y('Đức')));
    expect(y('Đức'), lessThan(y('Zoe')));
    expect(find.text('Bạn bè từ 12/10/2026'), findsOneWidget);
  });

  testWidgets('tab Bạn bè trống mời gửi link kết bạn', (tester) async {
    await openFriendsTab(tester, const []);

    expect(find.text('Chưa có bạn bè nào'), findsOneWidget);
    expect(find.text('Mời bạn bè'), findsOneWidget);
  });

  testWidgets('chữ hệ thống phóng 150%: nhãn tab kèm số đếm không tràn', (tester) async {
    useScreen(tester, const Size(360, 740), textScale: 1.5);

    await openFriendsTab(tester, const [Friend(id: 'u1', displayName: 'An', avatarUrl: null)]);

    expect(find.text('An'), findsOneWidget);
  });

  testWidgets('máy 320px: nhãn tab kèm số đếm không tràn', (tester) async {
    useScreen(tester, smallPhone);

    await openFriendsTab(tester, const [Friend(id: 'u1', displayName: 'An', avatarUrl: null)]);

    expect(find.text('An'), findsOneWidget);
  });

  testWidgets('xoay ngang: tab Bạn bè trống không tràn, vẫn tới được nút Mời bạn bè', (tester) async {
    useScreen(tester, landscapePhone);

    await openFriendsTab(tester, const []);
    await tester.ensureVisible(find.text('Mời bạn bè'));

    expect(find.text('Mời bạn bè').hitTestable(), findsOneWidget);
  });
}
