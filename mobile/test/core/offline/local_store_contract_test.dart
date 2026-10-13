import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/storage/hive_local_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';

import '../../support/in_memory_local_store.dart';

void _contract(String name, Future<LocalStore> Function() create, Future<void> Function() dispose) {
  group('LocalStore hợp đồng — $name', () {
    late LocalStore store;

    setUp(() async => store = await create());
    tearDown(dispose);

    test('putAll rồi get trả đúng giá trị', () async {
      await store.putAll(Boxes.expenses, {
        'g1|e1': {'id': 'e1', 'amount': '1000'},
      });
      expect(await store.get(Boxes.expenses, 'g1|e1'), {'id': 'e1', 'amount': '1000'});
      expect(await store.get(Boxes.expenses, 'g1|nope'), isNull);
    });

    test('getByPrefix chỉ trả key cùng tiền tố', () async {
      await store.putAll(Boxes.expenses, {
        'g1|e1': {'id': 'e1'},
        'g1|e2': {'id': 'e2'},
        'g2|e3': {'id': 'e3'},
      });
      final items = await store.getByPrefix(Boxes.expenses, Boxes.groupPrefix('g1'));
      expect(items.map((e) => e['id']).toSet(), {'e1', 'e2'});
    });

    test('deleteAll và deleteByPrefix chỉ xóa đúng phần cần xóa', () async {
      await store.putAll(Boxes.expenses, {
        'g1|e1': {'id': 'e1'},
        'g1|e2': {'id': 'e2'},
        'g2|e3': {'id': 'e3'},
      });
      await store.deleteAll(Boxes.expenses, ['g1|e1']);
      expect(await store.get(Boxes.expenses, 'g1|e1'), isNull);
      await store.deleteByPrefix(Boxes.expenses, Boxes.groupPrefix('g1'));
      expect(await store.getByPrefix(Boxes.expenses, 'g1|'), isEmpty);
      expect(await store.get(Boxes.expenses, 'g2|e3'), {'id': 'e3'});
    });

    test('clearAll xóa sạch các box bản sao', () async {
      for (final box in Boxes.cache) {
        await store.putAll(box, {
          'k': {'v': 1},
        });
      }
      await store.clearAll();
      for (final box in Boxes.cache) {
        expect(await store.get(box, 'k'), isNull);
      }
    });

    test('clearAll giữ nguyên hàng đợi và hàng đợi chết', () async {
      await store.putAll(Boxes.outbox, {
        'a': {'v': 1},
      });
      await store.putAll(Boxes.outboxDead, {
        'b': {'v': 2},
      });
      await store.clearAll();
      expect(await store.get(Boxes.outbox, 'a'), {'v': 1});
      expect(await store.get(Boxes.outboxDead, 'b'), {'v': 2});
    });

    test('getByPrefix với tiền tố rỗng trả mọi mục của box', () async {
      await store.putAll(Boxes.outbox, {
        'a': {'v': 1},
        'b': {'v': 2},
      });
      expect((await store.getByPrefix(Boxes.outbox, '')).length, 2);
    });

    test('watch phát sự kiện khi box đang theo dõi thay đổi', () async {
      final events = expectLater(store.watch([Boxes.groups]), emits(anything));
      await store.putAll(Boxes.groups, {
        Boxes.listKey: {'items': <dynamic>[]},
      });
      await events;
    });
  });
}

void main() {
  _contract('InMemoryLocalStore', () async => InMemoryLocalStore(), () async {});

  late Directory dir;
  late HiveLocalStore hive;
  _contract(
    'HiveLocalStore',
    () async {
      dir = await Directory.systemTemp.createTemp('hive_store_test');
      hive = await HiveLocalStore.openAt(dir.path);
      return hive;
    },
    () async {
      await hive.close();
      await dir.delete(recursive: true);
    },
  );
}
