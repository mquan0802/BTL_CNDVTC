import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/data/ledger_service.dart';
import 'package:group_expense/features/groups/presentation/ledger_tab.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';
import '../../support/screen_sizes.dart';

class FakeLedgerService implements LedgerService {
  FakeLedgerService(this.page, {this.olderPages = const {}});

  final LedgerPage page;

  /// Trang cũ hơn theo `offset` (> 0).
  final Map<int, LedgerPage> olderPages;
  final offsets = <int>[];
  Object? error;

  @override
  Future<LedgerPage> getLedger(String groupId, {int limit = 20, int offset = 0}) async {
    offsets.add(offset);
    if (error != null) throw error!;
    return offset == 0 ? page : olderPages[offset]!;
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DeviceOnline extends DeviceOnlineNotifier {
  @override
  bool build() => true;
}

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

class _ServerDown extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.offline;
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

Future<void> _pumpTab(
  WidgetTester tester, {
  required GroupDetail group,
  required LedgerPage page,
  InMemoryLocalStore? store,
  Object? error,
  bool deviceOnline = true,
  bool serverDown = false,
  FakeLedgerService? service,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ledgerServiceProvider.overrideWithValue(service ?? (FakeLedgerService(page)..error = error)),
        localStoreProvider.overrideWithValue(store ?? InMemoryLocalStore()),
        deviceOnlineProvider.overrideWith(deviceOnline ? _DeviceOnline.new : _DeviceOffline.new),
        if (serverDown) networkStatusProvider.overrideWith(_ServerDown.new),
      ],
      child: MaterialApp(home: Scaffold(body: LedgerTab(group: group))),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sự kiện khoản chi nêu tên khoản chi (và số tiền khi tạo); thiếu dữ liệu thì về câu chung', (tester) async {
    final page = LedgerPage(
      items: [
        LedgerEntry(
          id: 'c',
          groupId: 'group-1',
          actorUserId: 'u1',
          action: 'EXPENSE_CREATED',
          targetType: 'expense',
          targetId: 'x',
          beforeData: null,
          afterData: const {'title': 'Cafe', 'amount': '5000'},
          createdAt: DateTime.now(),
        ),
        LedgerEntry(
          id: 'u',
          groupId: 'group-1',
          actorUserId: 'u1',
          action: 'EXPENSE_UPDATED',
          targetType: 'expense',
          targetId: 'x',
          beforeData: const {'title': 'Cafe'},
          afterData: const {'title': 'Cafe sữa'},
          createdAt: DateTime.now(),
        ),
        LedgerEntry(
          id: 'd',
          groupId: 'group-1',
          actorUserId: 'u1',
          action: 'EXPENSE_DELETED',
          targetType: 'expense',
          targetId: 'x',
          beforeData: const {'title': 'Trà'},
          afterData: null,
          createdAt: DateTime.now(),
        ),
        LedgerEntry(
          id: 'o',
          groupId: 'group-1',
          actorUserId: 'u1',
          action: 'EXPENSE_CREATED',
          targetType: 'expense',
          targetId: 'x',
          beforeData: null,
          afterData: null,
          createdAt: DateTime.now(),
        ),
      ],
      total: 4,
      limit: 20,
      offset: 0,
    );

    await _pumpTab(tester, group: _detailWith([_member('u1', 'Hoài')]), page: page);

    expect(find.text('Hoài đã thêm "Cafe" · 5.000 đ'), findsOneWidget);
    expect(find.text('Hoài đã sửa "Cafe sữa"'), findsOneWidget);
    expect(find.text('Hoài đã xóa "Trà"'), findsOneWidget);
    expect(find.text('Hoài đã thêm một khoản chi'), findsOneWidget);
  });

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

  testWidgets('thay đổi ngoại tuyến bị loại: nêu rõ lý do (spec G3-8)', (tester) async {
    final page = LedgerPage(
      items: [
        LedgerEntry(
          id: 'e9',
          groupId: 'group-1',
          actorUserId: 'u1',
          action: 'EXPENSE_OFFLINE_CHANGE_DISCARDED',
          targetType: 'EXPENSE',
          targetId: 'x1',
          beforeData: null,
          afterData: const {'op': 'UPDATE', 'reason': 'SUPERSEDED'},
          createdAt: DateTime.now(),
        ),
      ],
      total: 1,
      limit: 20,
      offset: 0,
    );

    await _pumpTab(tester, group: _detailWith([_member('u1', 'Hoài')]), page: page);

    expect(find.text('Thay đổi ngoại tuyến không được áp dụng'), findsOneWidget);
    expect(find.text('Hoài — đã có bản mới hơn'), findsOneWidget);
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

  testWidgets('chữ hệ thống phóng 150%: tiêu đề dòng thời gian kèm số sự kiện không tràn', (tester) async {
    useScreen(tester, const Size(360, 740), textScale: 1.5);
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
      total: 128,
      limit: 20,
      offset: 0,
    );

    await _pumpTab(tester, group: _detailWith([_member('u1', 'Hoài')]), page: page);

    expect(find.text('128 sự kiện'), findsOneWidget);
  });

  testWidgets('không có sự kiện nào thì hiện trạng thái rỗng', (tester) async {
    await _pumpTab(
      tester,
      group: _detailWith([]),
      page: const LedgerPage(items: [], total: 0, limit: 20, offset: 0),
    );

    expect(find.text('Chưa có dữ liệu'), findsOneWidget);
  });

  testWidgets('tải được thì lưu trang vào kho; ngoại tuyến mở lại vẫn xem được kèm mốc cập nhật', (tester) async {
    final store = InMemoryLocalStore();
    final group = _detailWith([_member('u1', 'An')]);
    final page = LedgerPage(
      items: [
        LedgerEntry(
          id: 'e1',
          groupId: 'group-1',
          actorUserId: 'u1',
          action: 'GROUP_CREATED',
          targetType: 'group',
          targetId: 'group-1',
          beforeData: null,
          afterData: const {'name': 'Đà Lạt'},
          createdAt: DateTime.utc(2026, 10, 1),
        ),
      ],
      total: 1,
      limit: 20,
      offset: 0,
    );
    await _pumpTab(tester, group: group, page: page, store: store);
    expect(await store.get(Boxes.groups, Boxes.ledgerKey('group-1')), isNotNull);

    await tester.pumpWidget(const SizedBox());
    await _pumpTab(tester, group: group, page: page, store: store, error: connectionError(), deviceOnline: false);
    expect(find.text('Tạo nhóm'), findsOneWidget);
    expect(find.textContaining('Nhật ký cập nhật lúc'), findsOneWidget);
  });

  testWidgets('ngoại tuyến và chưa có bản lưu → trạng thái rỗng có ý nghĩa', (tester) async {
    await _pumpTab(
      tester,
      group: _detailWith(const []),
      page: const LedgerPage(items: [], total: 0, limit: 20, offset: 0),
      error: connectionError(),
      deviceOnline: false,
    );
    expect(
      find.text('Chưa có nhật ký ngoại tuyến cho nhóm này. Cần kết nối mạng một lần để tải.'),
      findsOneWidget,
    );
  });

  testWidgets('máy có mạng nhưng máy chủ chết → báo lỗi máy chủ kèm nút thử lại, không nói "cần mạng"', (tester) async {
    await _pumpTab(
      tester,
      group: _detailWith(const []),
      page: const LedgerPage(items: [], total: 0, limit: 20, offset: 0),
      error: connectionError(),
      serverDown: true,
    );
    // AppErrorView (có nút Thử lại), không phải thông báo "cần mạng" của trạng thái máy mất mạng.
    expect(find.text('Thử lại'), findsOneWidget);
    expect(find.textContaining('Cần kết nối mạng'), findsNothing);
  });

  testWidgets('có mạng: Tải thêm gọi máy chủ trang kế, lọc trùng, không ghi vào kho; hết thì ẩn nút', (tester) async {
    final store = InMemoryLocalStore();
    LedgerEntry entry(String id, String name) => LedgerEntry(
          id: id,
          groupId: 'group-1',
          actorUserId: 'u1',
          action: 'GROUP_CREATED',
          targetType: 'group',
          targetId: 'group-1',
          beforeData: null,
          afterData: {'name': name},
          createdAt: DateTime.utc(2026, 10, 1),
        );
    final first = LedgerPage(items: [entry('e3', 'Ba'), entry('e2', 'Hai')], total: 3, limit: 20, offset: 0);
    // Có sự kiện mới chen lên đầu giữa hai lần tải → trang kế lặp lại 'e2'.
    final service = FakeLedgerService(first, olderPages: {
      2: LedgerPage(items: [entry('e2', 'Hai'), entry('e1', 'Một')], total: 3, limit: 20, offset: 2),
    });
    await _pumpTab(tester, group: _detailWith([_member('u1', 'An')]), page: first, store: store, service: service);

    await tester.tap(find.text('Tải thêm'));
    await tester.pumpAndSettle();

    expect(service.offsets, [0, 2]);
    expect(find.text('An đã tạo nhóm "Một"'), findsOneWidget);
    expect(find.text('An đã tạo nhóm "Hai"'), findsOneWidget);
    expect(find.text('Tải thêm'), findsNothing);
    final saved = await store.get(Boxes.groups, Boxes.ledgerKey('group-1'));
    expect((saved!['items'] as List).length, 2, reason: 'trang cũ chỉ giữ trong RAM');
  });

  testWidgets('ngoại tuyến còn sự kiện cũ hơn: nhắc cần mạng thay cho nút Tải thêm', (tester) async {
    final store = InMemoryLocalStore();
    final group = _detailWith([_member('u1', 'An')]);
    final page = LedgerPage(
      items: [
        LedgerEntry(
          id: 'e2',
          groupId: 'group-1',
          actorUserId: 'u1',
          action: 'GROUP_CREATED',
          targetType: 'group',
          targetId: 'group-1',
          beforeData: null,
          afterData: const {'name': 'Đà Lạt'},
          createdAt: DateTime.utc(2026, 10, 1),
        ),
      ],
      total: 40,
      limit: 20,
      offset: 0,
    );
    await _pumpTab(tester, group: group, page: page, store: store);
    await tester.pumpWidget(const SizedBox());
    await _pumpTab(tester, group: group, page: page, store: store, error: connectionError(), deviceOnline: false);

    expect(find.text('Tải thêm'), findsNothing);
    expect(find.text('Kết nối mạng để xem các sự kiện cũ hơn'), findsOneWidget);
  });
}
