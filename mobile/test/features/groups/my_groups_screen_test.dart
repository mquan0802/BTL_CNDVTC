import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/presentation/my_groups_screen.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';
import '../../support/screen_sizes.dart';

class _OfflineStatus extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.offline;
}

/// Danh sách nhóm đã lưu trên máy, mạng tắt để màn chỉ đọc kho.
Future<void> _pumpGroups(WidgetTester tester, List<GroupSummary> groups) async {
  final store = InMemoryLocalStore();
  await store.putAll(Boxes.groups, {
    Boxes.listKey: {'items': [for (final g in groups) g.toJson()]},
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        groupsServiceProvider.overrideWithValue(FakeGroupsService()..listError = connectionError()),
        syncApiProvider.overrideWithValue(FakeSyncApi()..error = connectionError()),
        networkStatusProvider.overrideWith(_OfflineStatus.new),
      ],
      child: const MaterialApp(home: MyGroupsScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

GroupSummary _group(String id, String name, {String status = 'ACTIVE'}) =>
    GroupSummary(id: id, name: name, avatarUrl: null, status: status, myRole: 'MEMBER');

void main() {
  testWidgets('tab ngang chia nhóm đang hoạt động / đã chốt sổ, kèm số đếm', (tester) async {
    await _pumpGroups(tester, [
      _group('g1', 'Đà Lạt'),
      _group('g2', 'Phòng trọ'),
      _group('g3', 'Tết 2025', status: 'ARCHIVED'),
    ]);

    expect(find.text('2 hoạt động'), findsOneWidget);
    expect(find.text('Đang hoạt động (2)'), findsOneWidget);
    expect(find.text('Đã chốt sổ (1)'), findsOneWidget);
    expect(find.text('Đà Lạt'), findsOneWidget);
    expect(find.text('Tết 2025'), findsNothing);

    await tester.tap(find.text('Đã chốt sổ (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Tết 2025'), findsOneWidget);
    expect(find.text('Đà Lạt'), findsNothing);
  });

  testWidgets('tìm theo tên nhóm không cần gõ dấu; không còn thẻ tổng quan ví và thẻ lập nhóm', (tester) async {
    await _pumpGroups(tester, [_group('g1', 'Đà Lạt'), _group('g2', 'Phòng trọ')]);

    expect(find.textContaining('TỔNG QUAN'), findsNothing);
    expect(find.textContaining('Lập thêm nhóm'), findsNothing);

    await tester.enterText(find.byType(TextField), 'da lat');
    await tester.pumpAndSettle();

    expect(find.text('Đà Lạt'), findsOneWidget);
    expect(find.text('Phòng trọ'), findsNothing);
  });

  testWidgets('không tràn ở máy nhỏ', (tester) async {
    useScreen(tester, smallPhone);
    await _pumpGroups(tester, [_group('g1', 'Một nhóm có cái tên rất rất dài để thử máy nhỏ')]);
  });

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
          networkStatusProvider.overrideWith(_OfflineStatus.new),
        ],
        child: const MaterialApp(home: MyGroupsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nhóm đã lưu'), findsOneWidget);
  });
}
