import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/data/ledger_service.dart';
import 'package:group_expense/features/groups/presentation/ledger_tab.dart';

class FakeLedgerService implements LedgerService {
  FakeLedgerService(this.page);

  final LedgerPage page;

  @override
  Future<LedgerPage> getLedger(String groupId, {int limit = 20, int offset = 0}) async => page;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

GroupDetail _detailWith(List<GroupMember> members) {
  return GroupDetail(
    id: 'group-1',
    name: 'Chuyến đi Đà Lạt',
    avatarUrl: null,
    status: 'ACTIVE',
    myRole: 'OWNER',
    joinApproval: 'REQUIRED',
    members: members,
  );
}

GroupMember _member(String userId, String name) {
  return GroupMember(id: 'm-$userId', userId: userId, displayName: name, avatarUrl: null, role: 'MEMBER', joinedAt: DateTime(2026, 1, 1));
}

Future<void> _pumpTab(WidgetTester tester, {required GroupDetail group, required LedgerPage page}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [ledgerServiceProvider.overrideWithValue(FakeLedgerService(page))],
      child: MaterialApp(home: Scaffold(body: LedgerTab(group: group))),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hiện đúng tên thành viên và mô tả sự kiện tham gia nhóm', (tester) async {
    final page = LedgerPage(
      items: [
        LedgerEntry(
          id: 'e1',
          groupId: 'group-1',
          actorUserId: 'u1',
          action: 'MEMBER_ADDED',
          targetType: 'group_member',
          targetId: 'm-u1',
          beforeData: null,
          afterData: const {'memberId': 'm-u1', 'userId': 'u1'},
          createdAt: DateTime.now(),
        ),
      ],
      total: 1,
      limit: 20,
      offset: 0,
    );

    await _pumpTab(tester, group: _detailWith([_member('u1', 'Hoài')]), page: page);

    expect(find.text('Thành viên mới tham gia'), findsOneWidget);
    expect(find.text('Hoài đã tham gia nhóm'), findsOneWidget);
  });

  testWidgets('trưởng nhóm thêm người khác thì nêu tên người thêm và người được thêm', (tester) async {
    final page = LedgerPage(
      items: [
        LedgerEntry(
          id: 'e1b',
          groupId: 'group-1',
          actorUserId: 'owner',
          action: 'MEMBER_ADDED',
          targetType: 'group_member',
          targetId: 'm-u2',
          beforeData: null,
          afterData: const {'memberId': 'm-u2', 'userId': 'u2'},
          createdAt: DateTime.now(),
        ),
      ],
      total: 1,
      limit: 20,
      offset: 0,
    );

    await _pumpTab(tester, group: _detailWith([_member('owner', 'Hoài'), _member('u2', 'Bình')]), page: page);

    expect(find.text('Hoài đã thêm Bình vào nhóm'), findsOneWidget);
  });

  testWidgets('trưởng nhóm xóa người khác thì nêu tên người xóa và người bị xóa', (tester) async {
    final page = LedgerPage(
      items: [
        LedgerEntry(
          id: 'e3b',
          groupId: 'group-1',
          actorUserId: 'owner',
          action: 'MEMBER_REMOVED',
          targetType: 'group_member',
          targetId: 'm-u2',
          beforeData: const {'leftAt': null},
          afterData: const {'leftAt': '2026-01-01T00:00:00.000Z', 'userId': 'u2'},
          createdAt: DateTime.now(),
        ),
      ],
      total: 1,
      limit: 20,
      offset: 0,
    );

    await _pumpTab(tester, group: _detailWith([_member('owner', 'Hoài')]), page: page);

    expect(find.text('Hoài đã xóa Một thành viên khỏi nhóm'), findsOneWidget);
  });

  testWidgets('sự kiện chuyển quyền chủ nhóm nêu tên cả hai người', (tester) async {
    final page = LedgerPage(
      items: [
        LedgerEntry(
          id: 'e2',
          groupId: 'group-1',
          actorUserId: 'u1',
          action: 'OWNERSHIP_TRANSFERRED',
          targetType: 'group',
          targetId: 'group-1',
          beforeData: const {'ownerMemberId': 'm-u1', 'ownerUserId': 'u1'},
          afterData: const {'ownerMemberId': 'm-u2', 'ownerUserId': 'u2'},
          createdAt: DateTime.now(),
        ),
      ],
      total: 1,
      limit: 20,
      offset: 0,
    );

    await _pumpTab(tester, group: _detailWith([_member('u1', 'Hoài'), _member('u2', 'Túc')]), page: page);

    expect(find.text('Hoài đã chuyển quyền trưởng nhóm cho Túc'), findsOneWidget);
  });

  testWidgets('tự rời nhóm, không còn trong danh sách thành viên thì hiện tên chung chung', (tester) async {
    final page = LedgerPage(
      items: [
        LedgerEntry(
          id: 'e3',
          groupId: 'group-1',
          actorUserId: 'gone',
          action: 'MEMBER_REMOVED',
          targetType: 'group_member',
          targetId: 'm-gone',
          beforeData: const {'leftAt': null},
          afterData: const {'leftAt': '2026-01-01T00:00:00.000Z', 'userId': 'gone'},
          createdAt: DateTime.now(),
        ),
      ],
      total: 1,
      limit: 20,
      offset: 0,
    );

    await _pumpTab(tester, group: _detailWith([]), page: page);

    expect(find.text('Một thành viên đã rời khỏi nhóm'), findsOneWidget);
  });

  testWidgets('không có sự kiện nào thì hiện trạng thái rỗng', (tester) async {
    await _pumpTab(
      tester,
      group: _detailWith([]),
      page: const LedgerPage(items: [], total: 0, limit: 20, offset: 0),
    );

    expect(find.text('Chưa có dữ liệu'), findsOneWidget);
  });
}
