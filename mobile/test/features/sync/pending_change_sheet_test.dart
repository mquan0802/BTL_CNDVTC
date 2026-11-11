import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/features/sync/presentation/pending_change_sheet.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

void main() {
  late OutboxStore outbox;

  Future<OutboxOp> queueDelete({bool attempted = false}) async {
    outbox = OutboxStore(InMemoryLocalStore());
    await outbox.enqueueDelete(
        groupId: 'g1',
        ownerUserId: 'u1',
        base: {...expenseJson('e1', 'Ăn'), 'version': 1},
        clientTimestamp: DateTime.utc(2026));
    if (attempted) await outbox.abortSend((await outbox.beginSend('u1'))!.localId);
    return (await outbox.pending('u1')).single;
  }

  Future<void> open(WidgetTester tester, OutboxOp op) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [outboxStoreProvider.overrideWithValue(outbox)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(onPressed: () => showPendingChangeSheet(context, op: op), child: const Text('mở')),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  Future<void> cancelDelete(WidgetTester tester) async {
    await tester.tap(find.text('Hủy xóa'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Hủy xóa'));
    await tester.pumpAndSettle();
  }

  testWidgets('chờ xóa → "Hủy xóa" có xác nhận, xong thì thao tác rời hàng đợi', (tester) async {
    await open(tester, await queueDelete());

    expect(find.text('Đang chờ xóa trên máy chủ'), findsOneWidget);
    await cancelDelete(tester);

    expect(await outbox.pending('u1'), isEmpty);
  });

  testWidgets('thao tác đã gửi đi chưa rõ kết quả → báo cần mạng, không xóa', (tester) async {
    await open(tester, await queueDelete(attempted: true));

    await cancelDelete(tester);

    expect(find.text(OutboxEditRejected.awaitingServer), findsOneWidget);
    expect(await outbox.pending('u1'), hasLength(1));
  });
}
