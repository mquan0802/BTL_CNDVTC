import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';

import '../../support/in_memory_local_store.dart';

Map<String, dynamic> _body(String title) => {
      'title': title,
      'amount': '100000',
      'paidByMemberId': 'm1',
      'spentAt': '2026-10-09T05:00:00.000Z',
      'split': {
        'kind': 'EQUAL',
        'participants': ['m1', 'm2'],
      },
    };

Map<String, dynamic> _preview(String title) => {
      'title': title,
      'description': null,
      'amount': '100000',
      'paidByMemberId': 'm1',
      'spentAt': '2026-10-09T05:00:00.000Z',
      'shares': [
        {'groupMemberId': 'm1', 'amount': '50000'},
        {'groupMemberId': 'm2', 'amount': '50000'},
      ],
    };

void main() {
  late InMemoryLocalStore store;
  late OutboxStore outbox;
  var tick = 0;

  setUp(() {
    store = InMemoryLocalStore();
    tick = 0;
    outbox = OutboxStore(store, random: Random(1), clock: () => DateTime.utc(2026, 10, 9, 0, 0, tick++));
  });

  Future<String> enqueue(String title, {String owner = 'u1', String groupId = 'g1'}) =>
      outbox.enqueueCreate(groupId: groupId, ownerUserId: owner, body: _body(title), preview: _preview(title));

  test('khóa chống trùng sinh lúc xếp hàng: 32 ký tự hex, đọc lại nhiều lần vẫn là một', () async {
    final id = await enqueue('Ăn trưa');
    expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
    final a = (await outbox.pending('u1')).single;
    final b = (await outbox.pending('u1')).single;
    expect(a.localId, id);
    expect(b.localId, id);
  });

  test('preview được chuẩn hóa: id = localId, người tạo = chủ hàng đợi, ACTIVE', () async {
    final id = await enqueue('Ăn trưa');
    final op = (await outbox.pending('u1')).single;
    expect(op.preview['id'], id);
    expect(op.preview['createdByUserId'], 'u1');
    expect(op.preview['status'], 'ACTIVE');
    expect(op.op, OutboxOp.createExpense);
  });

  test('pending sắp theo thời điểm tạo và chỉ trả mục của đúng chủ, đúng nhóm', () async {
    await enqueue('A');
    await enqueue('B', owner: 'u2');
    await enqueue('C', groupId: 'g2');
    await enqueue('D');
    expect((await outbox.pending('u1')).map((o) => o.body['title']), ['A', 'C', 'D']);
    expect((await outbox.pending('u1', groupId: 'g1')).map((o) => o.body['title']), ['A', 'D']);
    expect((await outbox.pending('u2')).map((o) => o.body['title']), ['B']);
  });

  test('updatePending giữ localId và createdAt, chỉ đổi body và preview', () async {
    final id = await enqueue('Cũ');
    final before = (await outbox.pending('u1')).single;
    await outbox.updatePending(id, body: _body('Mới'), preview: _preview('Mới'));
    final after = (await outbox.pending('u1')).single;
    expect(after.localId, id);
    expect(after.createdAt, before.createdAt);
    expect(after.body['title'], 'Mới');
    expect(after.preview['title'], 'Mới');
    expect(after.preview['id'], id);
  });

  test('đang gửi thì không sửa, không xóa được', () async {
    final id = await enqueue('A');
    final sending = await outbox.beginSend('u1');
    expect(sending!.localId, id);
    expect(outbox.isSending(id), isTrue);
    await expectLater(outbox.updatePending(id, body: _body('B'), preview: _preview('B')), throwsA(isA<OutboxEditRejected>()));
    await expectLater(outbox.remove(id), throwsA(isA<OutboxEditRejected>()));
  });

  test('đã gửi xong (không còn trong hàng đợi) thì sửa bị từ chối', () async {
    final id = await enqueue('A');
    await outbox.beginSend('u1');
    await outbox.completeSend(id);
    await expectLater(outbox.updatePending(id, body: _body('B'), preview: _preview('B')), throwsA(isA<OutboxEditRejected>()));
    expect(await outbox.pending('u1'), isEmpty);
  });

  test('beginSend không trả lại mục đang gửi; abortSend trả nó về hàng chờ', () async {
    final a = await enqueue('A');
    final b = await enqueue('B');
    expect((await outbox.beginSend('u1'))!.localId, a);
    expect((await outbox.beginSend('u1'))!.localId, b);
    expect(await outbox.beginSend('u1'), isNull);
    await outbox.abortSend(a);
    expect(outbox.isSending(a), isFalse);
    expect((await outbox.beginSend('u1'))!.localId, a);
  });

  test('markDead chuyển sang hàng đợi chết kèm mã lỗi; revive trả về hàng chờ cùng khóa', () async {
    final id = await enqueue('A');
    await outbox.beginSend('u1');
    await outbox.markDead(id, status: 400, code: 'GROUP_ARCHIVED', message: 'Nhóm đã lưu trữ');
    expect(await outbox.pending('u1'), isEmpty);
    final dead = (await outbox.dead('u1')).single;
    expect(dead.isDead, isTrue);
    expect(dead.errorCode, 'GROUP_ARCHIVED');
    expect(dead.errorStatus, 400);
    expect(outbox.isSending(id), isFalse);

    await outbox.revive(id, body: _body('Sửa'), preview: _preview('Sửa'));
    expect(await outbox.dead('u1'), isEmpty);
    final alive = (await outbox.pending('u1')).single;
    expect(alive.localId, id);
    expect(alive.isDead, isFalse);
    expect(alive.errorCode, isNull);
    expect(alive.body['title'], 'Sửa');
  });

  test('remove xóa ở cả hai box', () async {
    final a = await enqueue('A');
    final b = await enqueue('B');
    await outbox.beginSend('u1');
    await outbox.markDead(a, status: 403, code: 'FORBIDDEN', message: 'x');
    await outbox.remove(a);
    await outbox.remove(b);
    expect(await outbox.pending('u1'), isEmpty);
    expect(await outbox.dead('u1'), isEmpty);
  });

  test('có ở cả hai box (app tắt giữa hai lần ghi) thì coi là đang chờ', () async {
    final id = await enqueue('A');
    final json = (await outbox.pending('u1')).single.toJson();
    await store.putAll(Boxes.outboxDead, {id: {...json, 'deadAt': '2026-10-09T00:00:00.000Z', 'errorCode': 'X'}});
    expect((await outbox.pending('u1')).single.localId, id);
    expect(await outbox.dead('u1'), isEmpty);
  });

  test('tài khoản khác đăng nhập: không thấy mục của người trước, mục vẫn còn trên đĩa', () async {
    await enqueue('Của A', owner: 'uA');
    await store.clearAll();
    expect(await outbox.pending('uB'), isEmpty);
    expect((await outbox.pending('uA')).single.body['title'], 'Của A');
  });

  test('watch phát khi hàng đợi đổi và khi trạng thái đang gửi đổi', () async {
    final id = await enqueue('A');
    final events = <void>[];
    final sub = outbox.watch().listen(events.add);
    await outbox.beginSend('u1');
    await outbox.abortSend(id);
    // Không `remove` được nữa: thao tác đã gửi đi mà chưa rõ kết quả thì bị khóa (spec G3-8, quyết định 5).
    await outbox.markDead(id, status: 400, code: 'X', message: 'x');
    await pumpEventQueue();
    await sub.cancel();
    expect(events.length, greaterThanOrEqualTo(3));
  });
}
