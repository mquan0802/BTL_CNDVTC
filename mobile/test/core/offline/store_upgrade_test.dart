import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/core/offline/storage/store_upgrade.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

void main() {
  late InMemoryLocalStore store;

  setUp(() async {
    store = InMemoryLocalStore();
    await store.putAll(Boxes.syncMeta, {
      'g1': {'revision': 7},
      Boxes.clockKey: {'offsetMs': 1000},
    });
    await store.putAll(Boxes.settlements, {
      Boxes.itemKey('g1', 's1'): settlementJson('s1', 'm1', 'm2', '1', 'COMPLETED'),
    });
    await store.putAll(Boxes.outbox, {
      'abc': {'localId': 'abc'},
    });
  });

  test('còn khoản chi thiếu version → xóa bản sao và mốc revision, giữ đồng hồ và hàng đợi', () async {
    await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): expenseJson('e1', 'Cũ')});

    await upgradeLocalStore(store);

    expect(await store.getByPrefix(Boxes.expenses, ''), isEmpty);
    expect(await store.getByPrefix(Boxes.settlements, ''), isEmpty);
    expect(await store.get(Boxes.syncMeta, 'g1'), isNull);
    expect(await store.get(Boxes.syncMeta, Boxes.clockKey), {'offsetMs': 1000});
    expect(await store.get(Boxes.outbox, 'abc'), isNotNull);
  });

  test('mọi khoản chi đã có version → không đụng gì', () async {
    await store.putAll(Boxes.expenses, {
      Boxes.itemKey('g1', 'e1'): {...expenseJson('e1', 'Mới'), 'version': 1},
    });

    await upgradeLocalStore(store);

    expect(await store.getByPrefix(Boxes.expenses, ''), hasLength(1));
    expect(await store.get(Boxes.syncMeta, 'g1'), {'revision': 7});
  });
}
