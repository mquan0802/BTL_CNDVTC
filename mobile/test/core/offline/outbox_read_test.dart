import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_finance.dart';
import 'package:group_expense/core/offline/cache/repositories.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/search/data/expense_search_service.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

Future<String> _enqueue(OutboxStore outbox, String title, {String owner = 'u1', String amount = '100000'}) =>
    outbox.enqueueCreate(
      groupId: 'g1',
      ownerUserId: owner,
      body: {'title': title, 'amount': amount},
      preview: {
        'title': title,
        'description': null,
        'amount': amount,
        'paidByMemberId': 'm1',
        'spentAt': '2026-10-09T05:00:00.000Z',
        'shares': [
          {'groupMemberId': 'm2', 'amount': amount},
        ],
      },
    );

void main() {
  late InMemoryLocalStore store;
  late OutboxStore outbox;
  late GroupFinanceRepository repo;

  setUp(() async {
    store = InMemoryLocalStore();
    outbox = OutboxStore(store);
    repo = GroupFinanceRepository(store, outbox: outbox, currentUserId: () async => 'u1');
    await store.putAll(Boxes.groups, {Boxes.detailKey('g1'): groupDetail().toJson()});
    await store.putAll(Boxes.expenses, {
      Boxes.itemKey('g1', 'e1'): expenseJson('e1', 'Đã đồng bộ', paidBy: 'm1', amount: '30000', shares: {'m2': '30000'}),
    });
  });

  test('danh sách ghép dòng đã đồng bộ, dòng chờ và dòng chết, mỗi dòng mang trạng thái', () async {
    await _enqueue(outbox, 'Chờ gửi');
    final deadId = await _enqueue(outbox, 'Bị từ chối');
    await outbox.markDead(deadId, status: 400, code: 'GROUP_ARCHIVED', message: 'x');
    final result = await repo.watchExpenses('g1', const ExpenseSearchFilter()).first;
    final states = {for (final e in result.items) e.summary.title: e.syncState};
    expect(states, {
      'Đã đồng bộ': SyncState.synced,
      'Chờ gửi': SyncState.pending,
      'Bị từ chối': SyncState.dead,
    });
  });

  test('tổng tiền và số dòng không tính mục chết', () async {
    final a = await _enqueue(outbox, 'A', amount: '20000');
    await _enqueue(outbox, 'B', amount: '50000');
    await outbox.markDead(a, status: 400, code: 'INVALID_SPLIT', message: 'x');
    final result = await repo.watchExpenses('g1', const ExpenseSearchFilter()).first;
    expect(result.items.length, 3);
    expect(result.totalCount, 2);
    expect(result.totalAmount, '80000'); // 30000 + 50000
  });

  test('số dư và tổng chi tiêu cộng mục chờ, bỏ mục chết', () async {
    final a = await _enqueue(outbox, 'A', amount: '20000');
    await _enqueue(outbox, 'B', amount: '50000');
    await outbox.markDead(a, status: 400, code: 'X', message: 'x');
    final finance = await repo.watchFinance('g1').first;
    expect(finance.totalSpent, '80000');
    expect(finance.expenseCount, 2);
    expect(finance.balances['m1'], '80000');
    expect(finance.balances['m2'], '-80000');
  });

  test('dòng đang gửi mang trạng thái sending', () async {
    final id = await _enqueue(outbox, 'A');
    await outbox.beginSend('u1');
    final result = await repo.watchExpenses('g1', const ExpenseSearchFilter()).first;
    expect(result.items.firstWhere((e) => e.summary.id == id).syncState, SyncState.sending);
  });

  test('không thấy mục của tài khoản khác', () async {
    await _enqueue(outbox, 'Của người khác', owner: 'u2');
    final result = await repo.watchExpenses('g1', const ExpenseSearchFilter()).first;
    expect(result.items.map((e) => e.summary.title), ['Đã đồng bộ']);
  });

  test('watchHasPending: true khi nhóm còn mục chờ, false khi chỉ còn mục chết', () async {
    final id = await _enqueue(outbox, 'A');
    expect(await repo.watchHasPending('g1').first, isTrue);
    await outbox.markDead(id, status: 400, code: 'X', message: 'x');
    expect(await repo.watchHasPending('g1').first, isFalse);
  });

  test('danh sách tự phát lại khi hàng đợi đổi', () async {
    final values = <int>[];
    final sub = repo.watchExpenses('g1', const ExpenseSearchFilter()).listen((r) => values.add(r.items.length));
    await pumpEventQueue();
    await _enqueue(outbox, 'Mới');
    await pumpEventQueue();
    await sub.cancel();
    expect(values.first, 1);
    expect(values.last, 2);
  });

  test('computeGroupBalances bỏ qua dòng chết', () {
    final dead = CachedExpense.fromJson(expenseJson('x', 'X', paidBy: 'm1', amount: '10', shares: {'m2': '10'}),
        syncState: SyncState.dead);
    expect(computeGroupBalances([dead], const []).values.every((v) => v == '0'), isTrue);
  });
}
