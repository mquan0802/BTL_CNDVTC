import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/core/offline/sync/outbox_sender.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

Map<String, dynamic> _srv(String id,
        {String status = 'ACTIVE', int version = 1, String updatedAt = '2026-11-01T00:00:00.000Z', String title = 'Gốc'}) =>
    {
      ...expenseJson(id, title, status: status),
      'groupId': 'g1',
      'version': version,
      'splitType': 'EQUAL',
      'receiptUrl': null,
      'updatedAt': updatedAt,
    };

void main() {
  late InMemoryLocalStore store;
  late OutboxStore outbox;
  late FakeOutboxApi api;
  late List<String> refreshed;
  late List<Duration> timers;
  var tick = 0;

  OutboxSender newSender() => OutboxSender(
        outbox: outbox,
        store: store,
        api: api,
        currentUserId: () async => 'u1',
        onGroupSent: refreshed.add,
        startTimer: (d, cb) {
          timers.add(d);
          return Timer(Duration.zero, () {});
        },
      );

  Future<String> queueUpdate(String id, Map<String, dynamic> body, {DateTime? at}) => outbox.enqueueUpdate(
        groupId: 'g1',
        ownerUserId: 'u1',
        base: _srv(id),
        body: body,
        preview: {..._srv(id), ...body},
        clientTimestamp: at ?? DateTime.utc(2026, 11, 2),
      );

  Future<String> queueDelete(String id) =>
      outbox.enqueueDelete(groupId: 'g1', ownerUserId: 'u1', base: _srv(id), clientTimestamp: DateTime.utc(2026, 11, 2));

  setUp(() {
    store = InMemoryLocalStore();
    tick = 0;
    outbox = OutboxStore(store, clock: () => DateTime.utc(2026, 11, 11).add(Duration(seconds: tick++)));
    api = FakeOutboxApi();
    refreshed = [];
    timers = [];
    api.server['e1'] = _srv('e1');
    api.server['e2'] = _srv('e2');
  });

  test('sửa: PATCH kèm version gốc, khóa = localId; thành công → ghi kho, xóa thao tác', () async {
    final id = await queueUpdate('e1', {'title': 'Mới'});
    await newSender().flush();

    expect(api.updates.single, {'title': 'Mới', 'version': 1});
    expect(api.keys, [id]);
    final saved = await store.get(Boxes.expenses, Boxes.itemKey('g1', 'e1'));
    expect(saved!['title'], 'Mới');
    expect(saved['version'], 2);
    expect(await outbox.pending('u1'), isEmpty);
    expect(refreshed, ['g1']);
  });

  test('VERSION_CONFLICT, máy chủ ACTIVE, bản trên máy mới hơn → gửi lại trên version mới', () async {
    api.server['e1'] = _srv('e1', version: 2);
    await queueUpdate('e1', {'title': 'Mới'});
    api.errors.add(httpError(409, code: 'VERSION_CONFLICT'));
    await newSender().flush();

    expect(api.updates.map((b) => b['version']), [1, 2]);
    expect(await outbox.pending('u1'), isEmpty);
  });

  test('VERSION_CONFLICT, bản trên máy cũ hơn → bỏ, ghi nhật ký SUPERSEDED kèm phần đổi, không gửi lại', () async {
    api.server['e1'] = _srv('e1', version: 2, updatedAt: '2026-11-03T00:00:00.000Z');
    final id = await queueUpdate('e1', {'title': 'Mới'});
    api.errors.add(httpError(409, code: 'VERSION_CONFLICT'));
    await newSender().flush();

    expect(api.updates, hasLength(1));
    expect(api.discards.single, {
      'expenseId': 'e1',
      'key': id,
      'op': 'UPDATE',
      'reason': 'SUPERSEDED',
      'clientTimestamp': '2026-11-02T00:00:00.000Z',
      'changes': {'title': 'Mới'},
    });
    expect(await outbox.pending('u1'), isEmpty);
  });

  test('máy chủ đã xóa → bỏ, ghi nhật ký DELETED_ON_SERVER', () async {
    api.server['e1'] = _srv('e1', status: 'DELETED', version: 2);
    await queueUpdate('e1', {'title': 'Mới'});
    api.errors.add(httpError(400, code: 'EXPENSE_DELETED'));
    await newSender().flush();

    expect(api.discards.single['reason'], 'DELETED_ON_SERVER');
    expect(await outbox.pending('u1'), isEmpty);
  });

  test('LOCKED, chỉ đổi tiêu đề → gửi lại trên version mới', () async {
    api.server['e1'] = _srv('e1', status: 'LOCKED', version: 2);
    await queueUpdate('e1', {'title': 'Mới'});
    api.errors.add(httpError(400, code: 'EXPENSE_LOCKED'));
    await newSender().flush();

    expect(api.updates.map((b) => b['version']), [1, 2]);
    expect(api.server['e1']!['title'], 'Mới');
    expect(await outbox.pending('u1'), isEmpty);
  });

  test('LOCKED, đổi tiền → xung đột kèm bản máy chủ, không gửi lại', () async {
    api.server['e1'] = _srv('e1', status: 'LOCKED', version: 2);
    final money = await queueUpdate('e1', {'amount': '20000', 'paidByMemberId': 'm1', 'split': <String, dynamic>{}});
    api.errors.add(httpError(400, code: 'EXPENSE_LOCKED'));
    await newSender().flush();

    final left = (await outbox.pending('u1')).single;
    expect(left.localId, money);
    expect(left.conflict!.reason, 'EXPENSE_LOCKED');
    expect(left.conflict!.server!['status'], 'LOCKED');
    expect(api.updates, hasLength(1));
  });

  test('lỗi nghiệp vụ khác (INVALID_SPLIT) → xung đột đúng mã', () async {
    await queueUpdate('e1', {'amount': '20000', 'paidByMemberId': 'm1', 'split': <String, dynamic>{}});
    api.errors.add(httpError(400, code: 'INVALID_SPLIT'));
    await newSender().flush();

    expect((await outbox.pending('u1')).single.conflict!.reason, 'INVALID_SPLIT');
  });

  test('403 → xung đột không có bản máy chủ, không gọi GET', () async {
    await queueUpdate('e1', {'title': 'Mới'});
    api.errors.add(httpError(403, code: 'FORBIDDEN'));
    await newSender().flush();

    final op = (await outbox.pending('u1')).single;
    expect(op.conflict!.status, 403);
    expect(op.conflict!.server, isNull);
    expect(api.gets, isEmpty);
  });

  test('ghi nhật ký lỗi mạng → thao tác còn trên đĩa với lý do bỏ; lượt sau ghi nhật ký rồi mới xóa', () async {
    api.server['e1'] = _srv('e1', version: 2, updatedAt: '2026-11-03T00:00:00.000Z');
    await queueUpdate('e1', {'title': 'Mới'});
    api.errors
      ..add(httpError(409, code: 'VERSION_CONFLICT'))
      ..add(connectionError());
    await newSender().flush();

    expect((await outbox.pending('u1')).single.discard, 'SUPERSEDED');
    await newSender().flush();
    expect(api.discards, hasLength(1));
    expect(await outbox.pending('u1'), isEmpty);
  });

  test('thao tác xung đột không chặn khoản chi khác', () async {
    api.server['e1'] = _srv('e1', status: 'LOCKED', version: 2);
    await queueUpdate('e1', {'amount': '1', 'paidByMemberId': 'm1', 'split': <String, dynamic>{}});
    await queueUpdate('e2', {'title': 'Khác'});
    api.errors.add(httpError(400, code: 'EXPENSE_LOCKED'));
    await newSender().flush();

    expect(api.server['e2']!['title'], 'Khác');
    expect((await outbox.pending('u1')).single.targetId, 'e1');
  });

  test('gửi lại tối đa 3 lần mỗi lượt rồi hẹn thử lại', () async {
    await queueUpdate('e1', {'title': 'Mới'}, at: DateTime.utc(2030));
    for (var i = 0; i < 4; i++) {
      api.errors.add(httpError(409, code: 'VERSION_CONFLICT'));
    }
    await newSender().flush();

    expect(api.updates, hasLength(4));
    expect(timers, hasLength(1));
    expect(await outbox.pending('u1'), hasLength(1));
  });

  test('lấy bản máy chủ lỗi mạng → giữ thao tác, dừng lượt', () async {
    await queueUpdate('e1', {'title': 'Mới'});
    api.errors.add(httpError(409, code: 'VERSION_CONFLICT'));
    api.getErrors.add(connectionError());
    await newSender().flush();

    final op = (await outbox.pending('u1')).single;
    expect(op.conflict, isNull);
    expect(op.discard, isNull);
  });

  test('xóa: DELETE kèm khóa → khoản biến khỏi kho', () async {
    await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): _srv('e1')});
    final id = await queueDelete('e1');
    await newSender().flush();

    expect(api.deletes, ['e1']);
    expect(api.keys, [id]);
    expect(await store.get(Boxes.expenses, Boxes.itemKey('g1', 'e1')), isNull);
    expect(await outbox.pending('u1'), isEmpty);
  });

  test('xóa khoản LOCKED → xung đột EXPENSE_LOCKED', () async {
    api.server['e1'] = _srv('e1', status: 'LOCKED', version: 2);
    await queueDelete('e1');
    api.errors.add(httpError(400, code: 'EXPENSE_LOCKED'));
    await newSender().flush();

    expect((await outbox.pending('u1')).single.conflict!.reason, 'EXPENSE_LOCKED');
  });
}
