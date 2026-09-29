import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/expenses/data/expenses_service.dart';
import 'package:group_expense/features/groups/data/group_invites_service.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/presentation/group_detail_screen.dart';
import 'package:group_expense/features/profile/data/profile_service.dart';
import 'package:group_expense/features/profile/data/profile_storage.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';

class FakeGroupsService implements GroupsService {
  FakeGroupsService(this.detail);

  final GroupDetail detail;

  @override
  Future<GroupDetail> getDetail(String groupId) async => detail;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeExpensesService implements ExpensesService {
  @override
  Future<ExpenseSummary> createExpense(String groupId, Map<String, dynamic> body) async {
    throw UnimplementedError();
  }

  @override
  Future<ExpensePage> listExpenses(String groupId, {String? cursor}) async {
    return const ExpensePage(items: [], nextCursor: null, total: 0);
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeProfileStorage implements ProfileStorage {
  @override
  Future<UserProfile?> readProfile() async =>
      const UserProfile(id: 'u1', name: 'Hoài', email: 'hoai@example.com');

  @override
  Future<void> saveProfile(UserProfile profile) async {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeProfileService implements ProfileService {
  @override
  Future<Map<String, dynamic>> getOwnProfile() async =>
      {'id': 'u1', 'displayName': 'Hoài', 'email': 'hoai@example.com', 'avatarUrl': null, 'isAdmin': false};

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeGroupInvitesService implements GroupInvitesService {
  final revoked = <String>[];

  @override
  Future<InviteLink> getInviteLink(String groupId) async =>
      const InviteLink(token: 'tok', deepLink: 'group_expense://group-invite/tok', expiresAt: null);

  @override
  Future<List<QrInvite>> listQrInvites(String groupId) async => [];

  @override
  Future<void> revokeQrInvite(String groupId, String inviteId) async => revoked.add(inviteId);

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

GroupDetail _makeDetail({String myRole = 'OWNER'}) {
  return GroupDetail(
    id: 'group-1',
    name: 'Chuyến đi Đà Lạt',
    avatarUrl: null,
    status: 'ACTIVE',
    myRole: myRole,
    joinApproval: 'REQUIRED',
    members: [
      GroupMember(
        id: 'm1',
        userId: 'u1',
        displayName: 'Hoài',
        avatarUrl: null,
        role: 'OWNER',
        joinedAt: DateTime(2026, 1, 1),
      ),
    ],
  );
}

Future<void> _pumpScreen(
  WidgetTester tester, {
  required GroupDetail detail,
  FakeGroupInvitesService? invites,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        groupsServiceProvider.overrideWithValue(FakeGroupsService(detail)),
        groupInvitesServiceProvider.overrideWithValue(invites ?? FakeGroupInvitesService()),
        expensesServiceProvider.overrideWithValue(FakeExpensesService()),
        profileStorageProvider.overrideWithValue(FakeProfileStorage()),
        profileServiceProvider.overrideWithValue(FakeProfileService()),
      ],
      child: MaterialApp(home: GroupDetailScreen(groupId: detail.id)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hiện tên nhóm, số thành viên thật và nút cấu hình cho chủ nhóm', (tester) async {
    await _pumpScreen(tester, detail: _makeDetail());

    expect(find.text('Chuyến đi Đà Lạt'), findsOneWidget);
    expect(find.text('1 thành viên'), findsOneWidget);
    expect(find.byIcon(Icons.settings_rounded), findsOneWidget);
  });

  testWidgets('thành viên thường vẫn thấy nút cấu hình (để rời nhóm, xem link)', (tester) async {
    await _pumpScreen(tester, detail: _makeDetail(myRole: 'MEMBER'));

    expect(find.byIcon(Icons.settings_rounded), findsOneWidget);
  });

  testWidgets('bấm cấu hình rồi Link nhóm mở bảng deep link', (tester) async {
    await _pumpScreen(tester, detail: _makeDetail());

    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Link nhóm'));
    await tester.pumpAndSettle();

    expect(find.text('Link nhóm'), findsOneWidget);
    expect(find.textContaining('group-invite/tok'), findsOneWidget);
  });
}
