import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/repositories.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/search/data/expense_search_service.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

void main() {
  late InMemoryLocalStore store;

  setUp(() => store = InMemoryLocalStore());

  test('dữ liệu hỏng trong kho: stream phát lỗi, không treo ở trạng thái đang tải', () async {
    await store.putAll(Boxes.groups, {Boxes.detailKey('g1'): {'id': 'g1'}});
    final repo = GroupsRepository(store);

    await expectLater(repo.watchGroupDetail('g1'), emitsError(isA<TypeError>()));
  });

  test('watchMyGroups phát null khi chưa có danh sách, rồi phát danh sách khi kho đổi', () async {
    final repo = GroupsRepository(store);
    final values = <Object?>[];
    final sub = repo.watchMyGroups().listen(values.add);
    await pumpEventQueue();
    await store.putAll(Boxes.groups, {
      Boxes.listKey: {
        'items': [
          {'id': 'g1', 'name': 'A', 'avatarUrl': null, 'status': 'ACTIVE', 'myRole': 'OWNER', 'myBalance': null},
        ],
      },
    });
    await pumpEventQueue();
    await sub.cancel();
    expect(values.first, isNull);
    expect((values.last! as List).length, 1);
  });

  test('watchExpenses lọc và cộng tổng trên kho, cập nhật khi có khoản chi mới', () async {
    final repo = GroupFinanceRepository(store);
    final values = <FilteredExpenses>[];
    final sub = repo.watchExpenses('g1', const ExpenseSearchFilter(q: 'an')).listen(values.add);
    await pumpEventQueue();
    await store.putAll(Boxes.expenses, {
      Boxes.itemKey('g1', 'e1'): expenseJson('e1', 'Ăn trưa', amount: '30000'),
      Boxes.itemKey('g1', 'e2'): expenseJson('e2', 'Taxi', amount: '20000'),
      Boxes.itemKey('g2', 'e3'): expenseJson('e3', 'Ăn tối nhóm khác', amount: '99999'),
    });
    await pumpEventQueue();
    await sub.cancel();
    expect(values.last.items.map((e) => e.summary.id).toList(), ['e1']);
    expect(values.last.totalAmount, '30000');
    expect(values.last.totalCount, 1);
  });

  test('watchFinance tính số dư từ kho và synced theo mốc đồng bộ', () async {
    await store.putAll(Boxes.groups, {Boxes.detailKey('g1'): groupDetail().toJson()});
    await store.putAll(Boxes.expenses, {
      Boxes.itemKey('g1', 'e1'): expenseJson('e1', 'A', paidBy: 'm1', amount: '100', shares: {'m1': '50', 'm2': '50'}),
    });
    final first = await GroupFinanceRepository(store).watchFinance('g1').first;
    expect(first.synced, isFalse);
    expect(first.balanceOfUser('u1'), '50');

    await store.putAll(Boxes.syncMeta, {
      'g1': {'revision': 1, 'lastSyncedAt': '2026-10-04T00:00:00.000Z', 'lastSyncFailed': false},
    });
    final second = await GroupFinanceRepository(store).watchFinance('g1').first;
    expect(second.synced, isTrue);
  });
}
