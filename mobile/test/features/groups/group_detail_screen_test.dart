import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/expenses/data/expenses_service.dart';
import 'package:group_expense/features/groups/data/group_invites_service.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/presentation/group_detail_screen.dart';
import 'package:group_expense/features/profile/data/profile_service.dart';
import 'package:group_expense/features/recurring/data/recurring_service.dart';
import 'package:group_expense/features/recurring/domain/recurring_models.dart';
import 'package:group_expense/features/profile/data/profile_storage.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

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
  Future<UserProfile?> readProfile() async => const UserProfile(id: 'u1', name: 'Hoài', email: 'hoai@example.com');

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

class _OfflineStatus extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.offline;
}

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

class _DeviceOnline extends DeviceOnlineNotifier {
  @override
  bool build() => true;
}

class _OnlineStatus extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.online;
}

final _members = [
  GroupMember(id: 'm1', userId: 'u1', displayName: 'An', avatarUrl: null, role: 'OWNER', joinedAt: DateTime.utc(2026)),
  GroupMember(id: 'm2', userId: 'u2', displayName: 'Bình', avatarUrl: null, role: 'MEMBER', joinedAt: DateTime.utc(2026)),
];

ChangesPage _page(List<Map<String, dynamic>> expenses) =>
    ChangesPage(expenses: expenses, settlements: const [], revision: expenses.length, hasMore: false);

Future<String> _enqueue(OutboxStore outbox, String title, {String amount = '20000'}) => outbox.enqueueCreate(
      groupId: 'g1',
      ownerUserId: 'u1',
      body: {
        'title': title,
        'amount': amount,
        'paidByMemberId': 'm1',
        'spentAt': '2026-10-09T05:00:00.000Z',
        'split': {'kind': 'EQUAL', 'participants': ['m1', 'm2']},
      },
      preview: {
        'title': title,
        'description': null,
        'amount': amount,
        'paidByMemberId': 'm1',
        'spentAt': '2026-10-09T05:00:00.000Z',
        'shares': [
          {'groupMemberId': 'm1', 'amount': amount},
        ],
      },
    );

Future<void> _pumpScreen(
  WidgetTester tester, {
  required GroupDetail detail,
  InMemoryLocalStore? store,
  FakeSyncApi? syncApi,
  FakeGroupsService? groups,
  OutboxStore? outbox,
  CountingOutboxSender? sender,
  bool offline = false,
  bool deviceOffline = false,
  FakeGroupInvitesService? invites,
  _FakeRecurringService? recurring,
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);

  // Gỡ cây cũ trước để mọi provider (kể cả trạng thái mạng) được dựng lại từ đầu.
  await tester.pumpWidget(const SizedBox());

  final s = store ?? InMemoryLocalStore();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(s),
        syncApiProvider.overrideWithValue(syncApi ?? FakeSyncApi()),
        groupsServiceProvider.overrideWithValue(groups ?? FakeGroupsService(detail: detail)),
        groupInvitesServiceProvider.overrideWithValue(invites ?? FakeGroupInvitesService()),
        expensesServiceProvider.overrideWithValue(FakeExpensesService()),
        profileStorageProvider.overrideWithValue(FakeProfileStorage()),
        profileServiceProvider.overrideWithValue(FakeProfileService()),
        outboxStoreProvider.overrideWithValue(outbox ?? OutboxStore(s)),
        outboxSenderProvider.overrideWithValue(sender ?? CountingOutboxSender()),
        recurringServiceProvider.overrideWithValue(recurring ?? _FakeRecurringService()),
        // Luôn có đủ override dù online hay offline: Riverpod không cho đổi số lượng override khi pump lại.
        networkStatusProvider.overrideWith(offline ? _OfflineStatus.new : _OnlineStatus.new),
        deviceOnlineProvider.overrideWith(deviceOffline ? _DeviceOffline.new : _DeviceOnline.new),
      ],
      child: MaterialApp(home: GroupDetailScreen(groupId: detail.id)),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

class _FakeRecurringService extends RecurringService {
  _FakeRecurringService({this.pending = const []}) : super(dio: Dio());

  final List<PendingRecurringRun> pending;
  final remindedGroups = <String>[];

  @override
  Future<List<PendingRecurringRun>> listPending() async => pending;

  @override
  Future<void> remindDebtors(String groupId) async => remindedGroups.add(groupId);
}

void main() {
  testWidgets('mất mạng, nhóm có dữ liệu cục bộ: lúc đang đọc kho không chớp "chưa có dữ liệu ngoại tuyến"', (tester) async {
    final store = InMemoryLocalStore();
    await store.putAll(Boxes.groups, {Boxes.detailKey('g1'): groupDetail().toJson()});

    await _pumpScreen(tester, detail: groupDetail(), store: store, deviceOffline: true, offline: true, settle: false);
    expect(find.textContaining('Chưa có dữ liệu ngoại tuyến'), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('Chuyến đi Đà Lạt'), findsOneWidget);
    expect(find.textContaining('Chưa có dữ liệu ngoại tuyến'), findsNothing);
  });

  testWidgets('hiện tên nhóm, số thành viên thật và nút cấu hình cho chủ nhóm', (tester) async {
    await _pumpScreen(tester, detail: groupDetail());

    expect(find.text('Chuyến đi Đà Lạt'), findsOneWidget);
    expect(find.text('1 thành viên'), findsOneWidget);
    expect(find.byIcon(Icons.settings_rounded), findsOneWidget);
  });

  testWidgets('thành viên thường vẫn thấy nút cấu hình (để rời nhóm, xem link)', (tester) async {
    final member = GroupDetail.fromJson({...groupDetail().toJson(), 'myRole': 'MEMBER'});
    await _pumpScreen(tester, detail: member);

    expect(find.byIcon(Icons.settings_rounded), findsOneWidget);
  });

  testWidgets('bấm cấu hình rồi Link nhóm mở bảng deep link', (tester) async {
    await _pumpScreen(tester, detail: groupDetail());

    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Link nhóm'));
    await tester.pumpAndSettle();

    expect(find.text('Link nhóm'), findsOneWidget);
    expect(find.textContaining('group-invite/tok'), findsOneWidget);
  });

  testWidgets('tab Khoản chi: tổng tiền bằng tổng BigInt của tập đang lọc', (tester) async {
    final api = FakeSyncApi(pages: {
      0: _page([expenseJson('e1', 'Ăn trưa', amount: '30000'), expenseJson('e2', 'Ăn tối', amount: '20000')]),
    });
    await _pumpScreen(tester, detail: groupDetail(members: _members), syncApi: api);

    expect(find.text('50k'), findsWidgets);
  });

  testWidgets('tab Khoản chi: chưa áp filter nào mà rỗng → "chưa có khoản chi"', (tester) async {
    await _pumpScreen(tester, detail: groupDetail(members: _members));
    expect(find.text('Nhóm chưa có khoản chi nào'), findsOneWidget);
  });

  testWidgets('tab Khoản chi: có từ khóa mà rỗng → "không tìm thấy khoản chi"', (tester) async {
    final api = FakeSyncApi(pages: {
      0: _page([expenseJson('e1', 'Ăn trưa')]),
    });
    await _pumpScreen(tester, detail: groupDetail(members: _members), syncApi: api);

    await tester.enterText(find.byKey(const Key('expense-search-field')), 'khong ton tai');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('Không tìm thấy khoản chi nào khớp'), findsOneWidget);
  });

  testWidgets('tab Khoản chi: áp 3 filter (từ khóa, trạng thái, người trả) rồi gỡ từng cái, lọc trên kho', (tester) async {
    final api = FakeSyncApi(pages: {
      0: _page([
        expenseJson('e1', 'Ăn trưa', paidBy: 'm1', status: 'LOCKED', spentAt: DateTime.utc(2026, 9, 4)),
        expenseJson('e2', 'Cà phê', paidBy: 'm1', status: 'LOCKED', spentAt: DateTime.utc(2026, 9, 3)),
        expenseJson('e3', 'Ăn tối', paidBy: 'm1', status: 'ACTIVE', spentAt: DateTime.utc(2026, 9, 2)),
        expenseJson('e4', 'Taxi', paidBy: 'm2', status: 'ACTIVE', spentAt: DateTime.utc(2026, 9, 1)),
      ]),
    });
    await _pumpScreen(tester, detail: groupDetail(members: _members), syncApi: api);

    await tester.enterText(find.byKey(const Key('expense-search-field')), 'an');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expense-search-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Đã khóa'));
    await tester.tap(find.text('An').first); // mục "Người đã trả" đứng trước "Thành viên phải chịu"
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();
    expect(find.text('Ăn trưa'), findsOneWidget);
    expect(find.text('Cà phê'), findsNothing);

    await tester.tap(find.descendant(of: find.byKey(const Key('chip-q')), matching: find.byIcon(Icons.close)));
    await tester.pumpAndSettle();
    expect(find.text('Cà phê'), findsOneWidget);
    expect(find.text('Ăn tối'), findsNothing);

    await tester.tap(find.descendant(of: find.byKey(const Key('chip-statuses')), matching: find.byIcon(Icons.close)));
    await tester.pumpAndSettle();
    expect(find.text('Ăn tối'), findsOneWidget);
    expect(find.text('Taxi'), findsNothing);

    await tester.tap(find.descendant(of: find.byKey(const Key('chip-paidBy')), matching: find.byIcon(Icons.close)));
    await tester.pumpAndSettle();
    expect(find.text('Taxi'), findsOneWidget);
  });

  testWidgets('đã tải khi có mạng, mất mạng, mở lại → vẫn xem được nhóm, khoản chi, số dư kèm nhãn tạm tính', (
    tester,
  ) async {
    final store = InMemoryLocalStore();
    final online = FakeSyncApi(pages: {
      0: _page([
        expenseJson('e1', 'Ăn trưa', paidBy: 'm1', amount: '100000', shares: {'m1': '50000', 'm2': '50000'}),
      ]),
    });
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, syncApi: online);
    expect(find.text('Ăn trưa'), findsOneWidget);

    // Mở lại khi không có mạng: mọi request đều lỗi kết nối.
    await _pumpScreen(
      tester,
      detail: groupDetail(members: _members),
      store: store,
      syncApi: FakeSyncApi()..error = connectionError(),
      groups: FakeGroupsService(detail: groupDetail(members: _members))..detailError = connectionError(),
      offline: true,
    );

    expect(find.text('Chuyến đi Đà Lạt'), findsOneWidget);
    expect(find.text('Ăn trưa'), findsOneWidget);
    expect(find.text('Số liệu tạm tính, chưa đồng bộ'), findsWidgets);
  });

  testWidgets('kho trống, máy mất mạng → báo cần kết nối mạng để tải', (tester) async {
    await _pumpScreen(
      tester,
      detail: groupDetail(),
      groups: FakeGroupsService(detail: groupDetail())..detailError = connectionError(),
      syncApi: FakeSyncApi()..error = connectionError(),
      deviceOffline: true,
    );

    expect(
      find.text('Chưa có dữ liệu ngoại tuyến cho nhóm này. Cần kết nối mạng một lần để tải.'),
      findsOneWidget,
    );
  });

  testWidgets('kho trống, server không phản hồi nhưng máy có mạng → báo lỗi máy chủ', (tester) async {
    await _pumpScreen(
      tester,
      detail: groupDetail(),
      groups: FakeGroupsService(detail: groupDetail())..detailError = connectionError(),
      syncApi: FakeSyncApi()..error = connectionError(),
      offline: true,
    );

    expect(find.text('Không kết nối được máy chủ. Vui lòng thử lại sau.'), findsOneWidget);
  });

  testWidgets('đang offline: vòng làm mới 30 giây không gọi API nào', (tester) async {
    final store = InMemoryLocalStore();
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, syncApi: FakeSyncApi());

    final groups = FakeGroupsService(detail: groupDetail(members: _members))..detailError = connectionError();
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, groups: groups, offline: true);
    final before = groups.detailCalls;

    await tester.pump(const Duration(seconds: 65));

    expect(groups.detailCalls, before);
  });

  testWidgets('server tắt: mở nhóm có dữ liệu cục bộ KHÔNG gọi API nào, chỉ hiện dữ liệu cục bộ', (tester) async {
    final store = InMemoryLocalStore();
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, syncApi: FakeSyncApi());

    final groups = FakeGroupsService(detail: groupDetail(members: _members));
    final api = FakeSyncApi();
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, groups: groups, syncApi: api, offline: true);

    expect(groups.detailCalls, 0);
    expect(api.calls, isEmpty);
    expect(find.text('Chuyến đi Đà Lạt'), findsOneWidget);
  });

  testWidgets('dòng chờ hiện "Chờ đồng bộ" và được cộng vào tổng; dòng chết hiện đỏ, không cộng', (tester) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    await _enqueue(outbox, 'Chờ gửi', amount: '20000');
    final dead = await _enqueue(outbox, 'Bị từ chối', amount: '70000');
    await outbox.markDead(dead, status: 400, code: 'GROUP_ARCHIVED', message: 'x');

    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, outbox: outbox);

    expect(find.text('Chờ đồng bộ'), findsOneWidget);
    expect(find.text('Chưa lưu được lên máy chủ'), findsOneWidget);
    expect(find.text('Tổng cộng (1)'), findsOneWidget);
    expect(find.text('20k'), findsWidgets);
  });

  testWidgets('chạm dòng chờ → sheet Sửa / Xóa; Xóa có xác nhận rồi bỏ khỏi hàng đợi', (tester) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    await _enqueue(outbox, 'Chờ gửi');
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, outbox: outbox);

    await tester.tap(find.text('Chờ gửi'));
    await tester.pumpAndSettle();
    expect(find.text('Khoản chi đang chờ gửi lên máy chủ'), findsOneWidget);
    expect(find.text('Sửa'), findsOneWidget);

    await tester.tap(find.text('Xóa'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
    await tester.pumpAndSettle();

    expect(await outbox.pending('u1'), isEmpty);
    expect(find.text('Chờ gửi'), findsNothing);
  });

  testWidgets('chạm dòng chết → hiện đề xuất theo mã lỗi; Gửi lại đưa về hàng chờ và gọi gửi', (tester) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    final sender = CountingOutboxSender();
    final id = await _enqueue(outbox, 'Bị từ chối');
    await outbox.markDead(id, status: 400, code: 'GROUP_ARCHIVED', message: 'Nhóm đã lưu trữ');
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, outbox: outbox, sender: sender);

    await tester.tap(find.text('Bị từ chối'));
    await tester.pumpAndSettle();
    expect(find.text('Nhóm đã được lưu trữ trong lúc bạn ngoại tuyến'), findsOneWidget);

    await tester.tap(find.text('Gửi lại'));
    await tester.pumpAndSettle();
    expect((await outbox.pending('u1')).single.localId, id);
    expect(sender.flushes, 1);
  });

  testWidgets('Bỏ một dòng chết phải xác nhận', (tester) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    final id = await _enqueue(outbox, 'Bị từ chối');
    await outbox.markDead(id, status: 403, code: 'FORBIDDEN', message: 'x');
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, outbox: outbox);

    await tester.tap(find.text('Bị từ chối'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ'));
    await tester.pumpAndSettle();
    expect(find.text('Khoản chi này chưa từng được lưu lên máy chủ. Bỏ đi sẽ mất vĩnh viễn.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Bỏ'));
    await tester.pumpAndSettle();
    expect(await outbox.dead('u1'), isEmpty);
  });

  testWidgets('ngoại tuyến: khoản chi đã đồng bộ vẫn sửa được (vào hàng đợi — spec G3-8)', (tester) async {
    final store = InMemoryLocalStore();
    await store.putAll(Boxes.groups, {Boxes.detailKey('g1'): groupDetail(members: _members).toJson()});
    await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): expenseJson('e1', 'Ăn trưa', paidBy: 'm1')});
    await _pumpScreen(
      tester,
      detail: groupDetail(members: _members),
      store: store,
      offline: true,
      deviceOffline: true,
      syncApi: FakeSyncApi()..error = connectionError(),
      groups: FakeGroupsService(detail: groupDetail(members: _members))..detailError = connectionError(),
    );

    final edit = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.edit_outlined));
    expect(edit.onPressed, isNotNull);
    expect(find.byTooltip('Sửa khoản chi'), findsOneWidget);
  });

  Map<String, dynamic> syncedJson() => {...expenseJson('e1', 'Ăn trưa', paidBy: 'm1'), 'version': 1};

  testWidgets('khoản chi đang xung đột → chip "Xung đột"', (tester) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): syncedJson()});
    final id = await outbox.enqueueUpdate(
        groupId: 'g1',
        ownerUserId: 'u1',
        base: syncedJson(),
        body: {'amount': '1'},
        preview: syncedJson(),
        clientTimestamp: DateTime.utc(2026));
    await outbox.markConflict(id, reason: 'EXPENSE_LOCKED', status: 400, message: 'x', server: syncedJson());
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, outbox: outbox);

    expect(find.text('Xung đột'), findsOneWidget);
  });

  testWidgets('khoản chi chờ xóa → chip "Chờ xóa", không cộng vào tổng', (tester) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): syncedJson()});
    await outbox.enqueueDelete(groupId: 'g1', ownerUserId: 'u1', base: syncedJson(), clientTimestamp: DateTime.utc(2026));
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, outbox: outbox);

    expect(find.text('Chờ xóa'), findsOneWidget);
    expect(find.text('Tổng cộng (0)'), findsOneWidget);
  });

  testWidgets('chủ nhóm bấm Nhắc nợ, xác nhận thì gọi API và báo đã gửi', (tester) async {
    final recurring = _FakeRecurringService();
    await _pumpScreen(tester, detail: groupDetail(), recurring: recurring);

    await tester.tap(find.text('Nhắc nợ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gửi nhắc nợ'));
    await tester.pumpAndSettle();

    expect(recurring.remindedGroups, ['g1']);
    expect(find.text('Đã gửi nhắc nợ'), findsOneWidget);
  });

  testWidgets('thành viên thường không thấy nút Nhắc nợ', (tester) async {
    final member = GroupDetail.fromJson({...groupDetail().toJson(), 'myRole': 'MEMBER'});
    await _pumpScreen(tester, detail: member);

    expect(find.text('Nhắc nợ'), findsNothing);
  });

  testWidgets('có kỳ định kỳ chờ mình nhập số tiền thì hiện banner của đúng nhóm', (tester) async {
    PendingRecurringRun run(String id, String groupId, String title) => PendingRecurringRun(
          id: id,
          ruleId: 'r-$id',
          groupId: groupId,
          title: title,
          periodKey: 'k',
          scheduledFor: DateTime.utc(2026, 12, 1),
          amount: '500000',
        );
    final recurring = _FakeRecurringService(pending: [run('1', 'g1', 'Tiền điện'), run('2', 'g9', 'Tiền nước')]);
    await _pumpScreen(tester, detail: groupDetail(), recurring: recurring);

    expect(find.text('Tiền điện đang chờ bạn nhập số tiền'), findsOneWidget);
    expect(find.textContaining('Tiền nước'), findsNothing);
  });
}
