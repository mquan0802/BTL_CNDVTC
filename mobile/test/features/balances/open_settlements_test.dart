import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/repositories.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/balances/domain/open_settlements.dart';

import '../../support/in_memory_local_store.dart';

CachedSettlement s(String id, String status) => CachedSettlement(
      id: id,
      payerMemberId: 'a',
      payeeMemberId: 'b',
      amount: '1000',
      status: status,
    );

void main() {
  test('chỉ giữ PENDING và AWAITING_CONFIRMATION', () {
    final result = openSettlements([
      s('1', 'PENDING'),
      s('2', 'AWAITING_CONFIRMATION'),
      s('3', 'COMPLETED'),
      s('4', 'REJECTED'),
      s('5', 'CANCELLED'),
    ]).map((e) => e.id).toList();

    expect(result, ['1', '2']);
  });

  test('watchSettlements phát lại khi kho đổi', () async {
    final store = InMemoryLocalStore();
    final repo = GroupFinanceRepository(store);
    final emitted = <List<String>>[];
    final sub = repo.watchSettlements('g1').listen((list) => emitted.add(list.map((e) => e.id).toList()));

    await Future<void>.delayed(Duration.zero);
    await store.putAll(Boxes.settlements, {
      'g1|x': {
        'id': 'x',
        'payerMemberId': 'a',
        'payeeMemberId': 'b',
        'amount': '1000',
        'status': 'PENDING',
      },
    });
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await sub.cancel();

    expect(emitted.first, isEmpty);
    expect(emitted.last, ['x']);
  });
}
