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

class _OfflineStatus extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.offline;
}

class _FakeFriends implements FriendsService {
  @override
  Future<List<Friend>> getFriends() async => const [];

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
}
