import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/repositories.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/search/data/expense_search_service.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

Map<String, dynamic> _synced(String id, String title, String amount) => {
      ...expenseJson(id, title, amount: amount, shares: {'m2': amount}),
      'version': 1,
      'splitType': 'EXACT',
      'receiptUrl': null,
      'updatedAt': '2026-11-01T00:00:00.000Z',
    };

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
      Boxes.itemKey('g1', 'e1'): _synced('e1', 'Một', '30000'),
      Boxes.itemKey('g1', 'e2'): _synced('e2', 'Hai', '10000'),
    });
  });

  Future<FilteredExpenses> read() => repo.watchExpenses('g1', const ExpenseSearchFilter()).first;

  Future<String> update(Map<String, dynamic> body, Map<String, dynamic> preview) => outbox.enqueueUpdate(
        groupId: 'g1',
        ownerUserId: 'u1',
        base: _synced('e1', 'Một', '30000'),
        body: body,
        preview: preview,
        clientTimestamp: DateTime.utc(2026, 11, 2),
      );

  test('chờ sửa → dòng hiện bản đã sửa, trạng thái pending, tổng tính theo bản đã sửa', () async {
    await update({'amount': '50000'}, _synced('e1', 'Một (sửa)', '50000'));
    final result = await read();
    final e1 = result.items.firstWhere((e) => e.summary.id == 'e1');
    expect(e1.summary.title, 'Một (sửa)');
    expect(e1.syncState, SyncState.pending);
    expect(e1.op?.op, OutboxOp.updateExpense);
    expect(result.items, hasLength(2));
    expect(result.totalAmount, '60000');
  });

  test('chờ xóa → trạng thái pendingDelete, không tính vào tổng', () async {
    await outbox.enqueueDelete(
        groupId: 'g1', ownerUserId: 'u1', base: _synced('e1', 'Một', '30000'), clientTimestamp: DateTime.utc(2026, 11, 2));
    final result = await read();
    expect(result.items.firstWhere((e) => e.summary.id == 'e1').syncState, SyncState.pendingDelete);
    expect(result.totalAmount, '10000');
    expect(result.totalCount, 1);
  });

  test('xung đột → hiện bản trong kho, trạng thái conflict, tính theo bản trong kho', () async {
    final id = await update({'amount': '50000'}, _synced('e1', 'Một', '50000'));
    await outbox.markConflict(id,
        reason: 'EXPENSE_LOCKED', status: 400, message: 'x', server: _synced('e1', 'Một', '30000'));
    final result = await read();
    final e1 = result.items.firstWhere((e) => e.summary.id == 'e1');
    expect(e1.syncState, SyncState.conflict);
    expect(e1.summary.amount, '30000');
    expect(result.totalAmount, '40000');
  });

  test('đang chờ ghi nhật ký bỏ → coi như dòng đã đồng bộ', () async {
    final id = await update({'title': 'x'}, _synced('e1', 'x', '30000'));
    await outbox.markDiscard(id, DiscardReason.superseded);
    final e1 = (await read()).items.firstWhere((e) => e.summary.id == 'e1');
    expect(e1.syncState, SyncState.synced);
    expect(e1.summary.title, 'Một');
  });

  test('nhóm còn thao tác sửa/xóa đang chờ → nhãn tạm tính bật', () async {
    await outbox.enqueueDelete(
        groupId: 'g1', ownerUserId: 'u1', base: _synced('e1', 'Một', '30000'), clientTimestamp: DateTime.utc(2026, 11, 2));
    expect(await repo.watchHasPending('g1').first, isTrue);
  });
}
