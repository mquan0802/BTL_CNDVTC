import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

/// Trang đầu trả bình thường, lần gọi thứ hai mất mạng — mô phỏng rớt mạng giữa hai trang.
class _FailsOnSecondCall extends FakeSyncApi {
  _FailsOnSecondCall(Map<int, ChangesPage> pages) : super(pages: pages);

  @override
  Future<ChangesPage> getChanges(String groupId, {required int since, int limit = 200}) {
    if (calls.isNotEmpty) {
      calls.add(since);
      throw connectionError();
    }
    return super.getChanges(groupId, since: since, limit: limit);
  }
}

/// Lần gọi `listMyGroups` đầu (phiên A) chờ [gate] rồi trả nhóm của A — lượt kéo còn đang bay lúc đổi tài khoản.
/// Các lần sau (phiên B) trả [groups].
class _GatedGroups extends FakeGroupsService {
  final gate = Completer<void>();
  var _first = true;

  @override
  Future<List<GroupSummary>> listMyGroups() async {
    if (!_first) return super.listMyGroups();
    _first = false;
    await gate.future;
    return const [GroupSummary(id: 'gA', name: 'Nhóm của A', avatarUrl: null, status: 'ACTIVE', myRole: 'OWNER')];
  }
}

void main() {
  late InMemoryLocalStore store;
  late FakeSyncApi api;
  late FakeGroupsService groups;
  late GroupSyncEngine engine;

  setUp(() {
    store = InMemoryLocalStore();
    api = FakeSyncApi();
    groups = FakeGroupsService();
    engine = GroupSyncEngine(store: store, syncApi: api, groups: groups, clock: () => DateTime.utc(2026, 10, 4));
  });

  test('kéo qua nhiều trang hasMore, lưu revision cuối và mốc đồng bộ', () async {
    api.pages[0] = ChangesPage(expenses: [expenseJson('e1', 'A')], settlements: const [], revision: 3, hasMore: true);
    api.pages[3] = ChangesPage(
      expenses: [expenseJson('e2', 'B')],
      settlements: [settlementJson('s1', 'm2', 'm1', '500', 'COMPLETED')],
      revision: 5,
      hasMore: false,
    );

    await engine.refresh('g1');

    expect(api.calls, [0, 3]);
    expect((await readCachedExpenses(store, 'g1')).map((e) => e.summary.id).toSet(), {'e1', 'e2'});
    expect((await readCachedSettlements(store, 'g1')).single.id, 's1');
    final meta = await engine.readMeta('g1');
    expect(meta.revision, 5);
    expect(meta.lastSyncedAt, DateTime.utc(2026, 10, 4));
    expect(meta.lastSyncFailed, isFalse);
    expect((await store.get(Boxes.groups, Boxes.detailKey('g1')))!['name'], 'Chuyến đi Đà Lạt');
  });

  test('khoản chi DELETED bị xóa khỏi kho', () async {
    api.pages[0] = ChangesPage(expenses: [expenseJson('e1', 'A')], settlements: const [], revision: 1, hasMore: false);
    await engine.refresh('g1');
    api.pages[1] = ChangesPage(
      expenses: [expenseJson('e1', 'A', status: 'DELETED')],
      settlements: const [],
      revision: 2,
      hasMore: false,
    );
    await engine.refresh('g1');
    expect(await readCachedExpenses(store, 'g1'), isEmpty);
  });

  test('lỗi giữa chừng: giữ dữ liệu và revision của trang đã ghi, đánh dấu lastSyncFailed', () async {
    final failing = _FailsOnSecondCall({
      0: ChangesPage(expenses: [expenseJson('e1', 'A')], settlements: const [], revision: 3, hasMore: true),
    });
    engine = GroupSyncEngine(store: store, syncApi: failing, groups: groups);

    await engine.refresh('g1');

    final meta = await engine.readMeta('g1');
    expect(meta.revision, 3);
    expect(meta.lastSyncFailed, isTrue);
    expect((await readCachedExpenses(store, 'g1')).single.summary.id, 'e1');
  });

  test('hai lần refresh đồng thời chỉ chạy một lượt', () async {
    await Future.wait([engine.refresh('g1'), engine.refresh('g1')]);
    expect(groups.detailCalls, 1);
  });

  test('verify: số dư lệch máy chủ → xóa kho nhóm và kéo lại từ since = 0', () async {
    api.pages[0] = ChangesPage(
      expenses: [
        expenseJson('e1', 'A', paidBy: 'm1', amount: '100', shares: {'m1': '50', 'm2': '50'}),
      ],
      settlements: const [],
      revision: 1,
      hasMore: false,
    );
    groups.balances = {'m1': '50', 'm2': '-50'};
    await engine.refresh('g1', verify: true);
    expect(api.calls, [0]); // khớp, không kéo lại

    // Giả lập kho bị sót: máy chủ báo số dư khác.
    groups.balances = {'m1': '70', 'm2': '-70'};
    api.calls.clear();
    await engine.refresh('g1', verify: true);
    expect(api.calls, [1, 0]); // lượt delta bình thường, rồi kéo lại từ đầu
  });

  test('403 khi lấy chi tiết nhóm → xóa dữ liệu nhóm và bỏ khỏi danh sách', () async {
    api.pages[0] = ChangesPage(expenses: [expenseJson('e1', 'A')], settlements: const [], revision: 1, hasMore: false);
    groups.groups = [const GroupSummary(id: 'g1', name: 'X', avatarUrl: null, status: 'ACTIVE', myRole: 'MEMBER')];
    await engine.syncMyGroups();

    await store.putAll(Boxes.groups, {Boxes.ledgerKey('g1'): {'items': <dynamic>[], 'total': 0}});
    groups.detailError = httpError(403);
    await engine.refresh('g1');

    expect(await readCachedExpenses(store, 'g1'), isEmpty);
    expect(await store.get(Boxes.groups, Boxes.detailKey('g1')), isNull);
    final list = (await store.get(Boxes.groups, Boxes.listKey))!['items'] as List<dynamic>;
    expect(list, isEmpty);
    expect(await store.get(Boxes.groups, Boxes.ledgerKey('g1')), isNull);
  });

  test('đổi phiên giữa lượt kéo danh sách nhóm → bỏ kết quả phiên cũ, lượt của phiên mới chạy riêng', () async {
    final slow = _GatedGroups();
    engine = GroupSyncEngine(store: store, syncApi: api, groups: slow);

    final oldPass = engine.syncMyGroups();
    await store.clearAll();
    engine.resetSession();
    final newPass = engine.syncMyGroups();
    expect(identical(newPass, oldPass), isFalse);

    await newPass;
    slow.gate.complete();
    await oldPass;

    expect((await store.get(Boxes.groups, Boxes.listKey))!['items'], isEmpty);
    expect(await store.get(Boxes.groups, Boxes.detailKey('gA')), isNull);
  });

  test('syncMyGroups lưu danh sách, mốc đồng bộ và làm mới từng nhóm', () async {
    groups.groups = [
      const GroupSummary(id: 'g1', name: 'A', avatarUrl: null, status: 'ACTIVE', myRole: 'OWNER'),
      const GroupSummary(id: 'g2', name: 'B', avatarUrl: null, status: 'ACTIVE', myRole: 'MEMBER'),
    ];
    await engine.syncMyGroups();

    final list = (await store.get(Boxes.groups, Boxes.listKey))!['items'] as List<dynamic>;
    expect(list, hasLength(2));
    expect((await engine.readMeta(Boxes.groupsMetaKey)).lastSyncedAt, isNotNull);
    expect(groups.detailCalls, 2);
  });

  test('mất mạng: không ném lỗi, đánh dấu lastSyncFailed', () async {
    groups.detailError = connectionError();
    await engine.refresh('g1');
    expect((await engine.readMeta('g1')).lastSyncFailed, isTrue);
  });

  test('server không phản hồi: lần gọi tự động (refresh, syncMyGroups) không gọi API nào', () async {
    final down = GroupSyncEngine(store: store, syncApi: api, groups: groups, serverReachable: () => false);
    groups.groups = [const GroupSummary(id: 'g1', name: 'A', avatarUrl: null, status: 'ACTIVE', myRole: 'OWNER')];

    await down.refresh('g1', verify: true);
    await down.syncMyGroups();

    expect(groups.detailCalls, 0);
    expect(api.calls, isEmpty);
  });

  test('server không phản hồi nhưng người dùng chủ động thử lại (force) thì vẫn gọi', () async {
    final down = GroupSyncEngine(store: store, syncApi: api, groups: groups, serverReachable: () => false);
    groups.groups = [const GroupSummary(id: 'g1', name: 'A', avatarUrl: null, status: 'ACTIVE', myRole: 'OWNER')];

    await down.refresh('g1', verify: true, force: true);
    await down.syncMyGroups(force: true);

    expect(groups.detailCalls, greaterThan(0));
  });

  test('verify lệch → xóa kho nhóm nhưng hàng đợi còn nguyên', () async {
    await store.putAll(Boxes.outbox, {
      'q1': {'localId': 'q1', 'groupId': 'g1'},
    });
    api.pages[0] = ChangesPage(
      expenses: [expenseJson('e1', 'A', paidBy: 'm1', amount: '100', shares: {'m1': '50', 'm2': '50'})],
      settlements: const [],
      revision: 1,
      hasMore: false,
    );
    groups.balances = {'m1': '70', 'm2': '-70'};
    await engine.refresh('g1', verify: true);
    expect(await store.get(Boxes.outbox, 'q1'), isNotNull);
  });
}
