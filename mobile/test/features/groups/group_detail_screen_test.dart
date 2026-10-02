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
import 'package:group_expense/features/search/data/expense_search_service.dart';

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

/// Trả về kết quả theo đúng filter nhận được, qua [resultForFilter] — cho
/// phép mỗi ca test tự định nghĩa dữ liệu khác nhau theo từng filter áp vào.
class FakeExpenseSearchService implements ExpenseSearchService {
  FakeExpenseSearchService(this.resultForFilter);

  final ExpenseSearchResult Function(ExpenseSearchFilter filter) resultForFilter;

  @override
  Future<ExpenseSearchResult> search(
    String groupId,
    ExpenseSearchFilter filter, {
    int limit = 20,
    String? cursor,
  }) async {
    return resultForFilter(filter);
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ExpenseSummary _summary(String id, String title, {String paidByMemberId = 'm1'}) {
  return ExpenseSummary(
    id: id,
    title: title,
    amount: '10000',
    paidByMemberId: paidByMemberId,
    createdByUserId: 'u1',
    spentAt: DateTime(2026, 9, 28),
    status: 'ACTIVE',
    shares: const [],
  );
}

ExpenseSearchResult _emptySearchResult() =>
    const ExpenseSearchResult(items: [], nextCursor: null, totalAmount: '0', totalCount: 0);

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

GroupDetail _makeDetail({String myRole = 'OWNER', List<GroupMember>? members}) {
  return GroupDetail(
    id: 'group-1',
    name: 'Chuyến đi Đà Lạt',
    avatarUrl: null,
    status: 'ACTIVE',
    myRole: myRole,
    joinApproval: 'REQUIRED',
    members: members ??
        [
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
  FakeExpenseSearchService? search,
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
        expenseSearchServiceProvider.overrideWithValue(search ?? FakeExpenseSearchService((_) => _emptySearchResult())),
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

  testWidgets('tab Khoản chi: tổng tiền hiển thị đúng totalAmount từ server, không tự cộng items', (tester) async {
    final search = FakeExpenseSearchService(
      (filter) => ExpenseSearchResult(
        items: [_summary('e1', 'Ăn trưa'), _summary('e2', 'Ăn tối')],
        nextCursor: null,
        totalAmount: '999999',
        totalCount: 2,
      ),
    );

    await _pumpScreen(tester, detail: _makeDetail(), search: search);

    expect(find.textContaining('999.999'), findsOneWidget);
    expect(find.textContaining('20.000'), findsNothing);
  });

  testWidgets('tab Khoản chi: chưa áp filter nào mà rỗng → "chưa có khoản chi"', (tester) async {
    await _pumpScreen(
      tester,
      detail: _makeDetail(),
      search: FakeExpenseSearchService((_) => _emptySearchResult()),
    );

    expect(find.text('Nhóm chưa có khoản chi nào'), findsOneWidget);
  });

  testWidgets('tab Khoản chi: có từ khóa mà rỗng → "không tìm thấy khoản chi"', (tester) async {
    final search = FakeExpenseSearchService(
      (filter) => ExpenseSearchResult(items: const [], nextCursor: null, totalAmount: '0', totalCount: filter.q == null ? 1 : 0),
    );

    await _pumpScreen(tester, detail: _makeDetail(), search: search);
    await tester.enterText(find.byKey(const Key('expense-search-field')), 'khong ton tai');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('Không tìm thấy khoản chi nào khớp'), findsOneWidget);
  });

  testWidgets('tab Khoản chi: áp 3 filter (từ khóa, trạng thái, người trả) rồi gỡ từng cái, danh sách cập nhật đúng', (
    tester,
  ) async {
    final detail = _makeDetail(
      members: [
        GroupMember(id: 'm1', userId: 'u1', displayName: 'An', avatarUrl: null, role: 'OWNER', joinedAt: DateTime(2026, 1, 1)),
      ],
    );
    final search = FakeExpenseSearchService((filter) {
      final hasQ = filter.q != null && filter.q!.isNotEmpty;
      final hasStatus = filter.statuses != null && filter.statuses!.isNotEmpty;
      final hasPaidBy = filter.paidByMemberIds.isNotEmpty;

      if (hasQ && hasStatus && hasPaidBy) {
        return ExpenseSearchResult(items: [_summary('e-qsp', 'Kết quả q+status+paidBy')], nextCursor: null, totalAmount: '1', totalCount: 1);
      }
      if (hasStatus && hasPaidBy) {
        return ExpenseSearchResult(items: [_summary('e-sp', 'Kết quả status+paidBy')], nextCursor: null, totalAmount: '1', totalCount: 1);
      }
      if (hasPaidBy) {
        return ExpenseSearchResult(items: [_summary('e-p', 'Kết quả chỉ paidBy')], nextCursor: null, totalAmount: '1', totalCount: 1);
      }
      return ExpenseSearchResult(items: [_summary('e-none', 'Không còn filter nào')], nextCursor: null, totalAmount: '1', totalCount: 1);
    });

    await _pumpScreen(tester, detail: detail, search: search);

    await tester.enterText(find.byKey(const Key('expense-search-field')), 'an trua');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('expense-search-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đã khóa'));
    await tester.tap(find.text('An').first);
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();

    expect(find.text('Kết quả q+status+paidBy'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byKey(const Key('chip-q')), matching: find.byIcon(Icons.close)));
    await tester.pumpAndSettle();
    expect(find.text('Kết quả status+paidBy'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byKey(const Key('chip-statuses')), matching: find.byIcon(Icons.close)));
    await tester.pumpAndSettle();
    expect(find.text('Kết quả chỉ paidBy'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byKey(const Key('chip-paidBy')), matching: find.byIcon(Icons.close)));
    await tester.pumpAndSettle();
    expect(find.text('Không còn filter nào'), findsOneWidget);
  });
}
