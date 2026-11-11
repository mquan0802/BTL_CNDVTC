import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

Map<String, dynamic> _base(String id, {int version = 1, String status = 'ACTIVE'}) => {
      ...expenseJson(id, 'Gốc', status: status),
      'version': version,
      'splitType': 'EQUAL',
      'receiptUrl': null,
      'updatedAt': '2026-11-01T00:00:00.000Z',
    };

void main() {
  late InMemoryLocalStore store;
  late OutboxStore outbox;
  var tick = 0;
  final t1 = DateTime.utc(2026, 11, 2);
  final t2 = DateTime.utc(2026, 11, 3);

  setUp(() {
    store = InMemoryLocalStore();
    tick = 0;
    outbox = OutboxStore(store, random: Random(1), clock: () => DateTime.utc(2026, 11, 11, 0, 0, tick++));
  });

  Future<String> update(String id, Map<String, dynamic> body, {DateTime? at}) => outbox.enqueueUpdate(
        groupId: 'g1',
        ownerUserId: 'u1',
        base: _base(id),
        body: body,
        preview: {..._base(id), ...body},
        clientTimestamp: at ?? t1,
      );

  test('sửa khoản đã đồng bộ → thao tác UPDATE mang targetId, base, preview giữ id khoản chi', () async {
    final localId = await update('e1', {'title': 'Mới'});
    final op = (await outbox.pending('u1')).single;
    expect(op.localId, localId);
    expect(op.op, OutboxOp.updateExpense);
    expect(op.targetId, 'e1');
    expect(op.base!['version'], 1);
    expect(op.preview['id'], 'e1');
    expect(op.preview['title'], 'Mới');
    expect(op.clientTimestamp, t1);
    expect(op.attempted, isFalse);
  });

  test('sửa tiếp khi chưa gửi → gộp vào thao tác cũ: cùng localId, giữ base, body và mốc mới', () async {
    final first = await update('e1', {'title': 'A'});
    final second = await update('e1', {'title': 'B', 'description': 'x'}, at: t2);
    expect(second, first);
    final op = (await outbox.pending('u1')).single;
    expect(op.body, {'title': 'B', 'description': 'x'});
    expect(op.base!['title'], 'Gốc');
    expect(op.clientTimestamp, t2);
  });

  test('xóa khi đang chờ sửa → thao tác thành DELETE, body rỗng, giữ localId', () async {
    final id = await update('e1', {'title': 'A'});
    final del = await outbox.enqueueDelete(groupId: 'g1', ownerUserId: 'u1', base: _base('e1'), clientTimestamp: t2);
    expect(del, id);
    final op = (await outbox.pending('u1')).single;
    expect(op.op, OutboxOp.deleteExpense);
    expect(op.body, isEmpty);
    expect(op.preview['title'], 'Gốc');
  });

  test('beginSend ghi attempted xuống đĩa; sau khi hủy gửi, sửa tiếp bị từ chối', () async {
    await update('e1', {'title': 'A'});
    final sending = await outbox.beginSend('u1');
    expect(sending!.attempted, isTrue);
    await outbox.abortSend(sending.localId);

    final reread = OutboxStore(store);
    expect((await reread.pending('u1')).single.attempted, isTrue);
    await expectLater(
      update('e1', {'title': 'B'}),
      throwsA(isA<OutboxEditRejected>().having((e) => e.message, 'message', OutboxEditRejected.awaitingServer)),
    );
  });

  test('vá G3-7: sửa hoặc xóa thao tác TẠO đã từng gửi đi bị từ chối', () async {
    final id = await outbox.enqueueCreate(
        groupId: 'g1', ownerUserId: 'u1', body: {'title': 'A'}, preview: expenseJson('x', 'A'));
    await outbox.abortSend((await outbox.beginSend('u1'))!.localId);
    await expectLater(
      outbox.updatePending(id, body: {'title': 'B'}, preview: expenseJson('x', 'B')),
      throwsA(isA<OutboxEditRejected>()),
    );
    await expectLater(outbox.remove(id), throwsA(isA<OutboxEditRejected>()));
  });

  test('markConflict giữ thao tác trong hàng đợi kèm bản máy chủ; beginSend bỏ qua nó', () async {
    final id = await update('e1', {'amount': '20000'});
    await outbox.beginSend('u1');
    await outbox.markConflict(id,
        reason: 'EXPENSE_LOCKED', status: 400, message: 'khóa', server: _base('e1', version: 2, status: 'LOCKED'));

    final op = (await outbox.pending('u1')).single;
    expect(op.conflict!.reason, 'EXPENSE_LOCKED');
    expect(op.conflict!.server!['status'], 'LOCKED');
    expect(op.attempted, isFalse);
    expect(outbox.isSending(id), isFalse);
    expect(await outbox.beginSend('u1'), isNull);
    await expectLater(
      update('e1', {'title': 'Z'}),
      throwsA(isA<OutboxEditRejected>().having((e) => e.message, 'message', OutboxEditRejected.inConflict)),
    );
  });

  test('rebase: base = bản máy chủ, bỏ xung đột, attempted về false, thay body/preview/mốc nếu truyền', () async {
    final id = await update('e1', {'amount': '20000'});
    await outbox.markConflict(id, reason: 'INVALID_SPLIT', status: 400, message: 'x', server: _base('e1', version: 3));
    final op = await outbox.rebase(id,
        server: _base('e1', version: 3),
        body: {'title': 'Gộp'},
        preview: {..._base('e1'), 'title': 'Gộp'},
        clientTimestamp: t2);

    expect(op!.base!['version'], 3);
    expect(op.conflict, isNull);
    expect(op.body, {'title': 'Gộp'});
    expect(op.preview['id'], 'e1');
    expect(op.clientTimestamp, t2);
    expect((await outbox.beginSend('u1'))!.localId, id);
  });

  test('markDiscard đặt lý do bỏ, thao tác vẫn nằm trên đĩa để gửi nhật ký', () async {
    final id = await update('e1', {'title': 'A'});
    final op = await outbox.markDiscard(id, DiscardReason.superseded);
    expect(op!.discard, DiscardReason.superseded);
    expect((await outbox.pending('u1')).single.discard, DiscardReason.superseded);
  });

  test('mục G3-7 cũ (không có trường mới) vẫn đọc được', () async {
    await store.putAll(Boxes.outbox, {
      'old': {
        'localId': 'old',
        'op': 'CREATE_EXPENSE',
        'groupId': 'g1',
        'ownerUserId': 'u1',
        'createdAt': '2026-10-09T00:00:00.000Z',
        'body': {'title': 'A'},
        'preview': expenseJson('old', 'A'),
      },
    });
    final op = (await outbox.pending('u1')).single;
    expect(op.attempted, isFalse);
    expect(op.conflict, isNull);
    expect(op.targetId, isNull);
  });

  test('watchSnapshot chia nhóm cần xử lý / đang chờ', () async {
    final a = await update('e1', {'title': 'A'});
    await update('e2', {'title': 'B'});
    await outbox.markConflict(a, reason: 'INVALID_SPLIT', status: 400, message: 'x', server: _base('e1'));
    final snap = await outbox.watchSnapshot(() async => 'u1').first;
    expect(snap.needsAction.map((o) => o.targetId), ['e1']);
    expect(snap.waiting.map((o) => o.targetId), ['e2']);
    expect(snap.total, 2);
  });
}
