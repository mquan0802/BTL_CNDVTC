import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/features/debt_book/data/debt_book_queue.dart';
import 'package:group_expense/features/debt_book/data/debt_book_service.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';

import '../../support/offline_fakes.dart';

const _me = 'u-me';

GroupDetail _hidden(String id) => GroupDetail.fromJson({
      ...groupDetail(
        id: id,
        name: 'An, Tôi',
        members: [
          GroupMember(
              id: 'm-me',
              userId: _me,
              displayName: 'Tôi',
              avatarUrl: null,
              role: 'MEMBER',
              joinedAt: DateTime.utc(2026)),
          GroupMember(
              id: 'm-an',
              userId: 'u-an',
              displayName: 'An',
              avatarUrl: null,
              role: 'MEMBER',
              joinedAt: DateTime.utc(2026)),
        ],
      ).toJson(),
      'kind': 'HIDDEN',
    });

OutboxOp _op(
  String localId,
  String kind, {
  String groupId = 'g-book',
  String? targetId,
  Map<String, dynamic>? preview,
  OutboxConflict? conflict,
  String? discard,
}) =>
    OutboxOp(
      localId: localId,
      op: kind,
      groupId: groupId,
      ownerUserId: _me,
      createdAt: DateTime.utc(2026, 11, 19),
      body: const {},
      preview: preview ?? expenseJson(targetId ?? localId, 'Khoản $localId'),
      targetId: targetId,
      conflict: conflict,
      discard: discard,
    );

DebtBookExpense _server(String id) => DebtBookExpense(
      id: id,
      groupId: 'g-book',
      spentAt: DateTime(2026, 11, 1),
      title: 'Bản máy chủ $id',
      amount: '10000',
      payerName: 'Tôi',
      paidByMe: true,
      otherMemberNames: const ['An'],
      myShare: '0',
    );

void main() {
  final groups = {'g-book': _hidden('g-book')};

  DebtBookQueue build(List<OutboxOp> pending, {List<OutboxOp> dead = const [], Set<String> sending = const {}}) =>
      buildDebtBookQueue(
        pending: pending,
        dead: dead,
        hiddenGroups: groups,
        myUserId: _me,
        isSending: sending.contains,
      );

  test('khoản tạo mới đang chờ: thành dòng có người trả, người cùng khoản, phần của mình', () {
    final queue = build([
      _op('l1', OutboxOp.createExpense,
          preview: expenseJson('l1', 'Ăn trưa',
              paidBy: 'm-an', amount: '300000', shares: {'m-me': '150000', 'm-an': '150000'})),
    ], sending: {
      'l1'
    });

    final row = queue.creates.single;
    expect(row.title, 'Ăn trưa');
    expect(row.paidByMe, isFalse);
    expect(row.payerName, 'An');
    expect(row.otherMemberNames, ['An']);
    expect(row.myShare, '150000');
    expect(row.syncState, SyncState.sending);
    expect(row.local, isNotNull);
  });

  test('sửa/xóa/xung đột phủ lên đúng dòng của máy chủ; khoản gửi hỏng vẫn hiện', () {
    final queue = build(
      [
        _op('l2', OutboxOp.updateExpense, targetId: 'e-edit', preview: expenseJson('e-edit', 'Tên đã sửa')),
        _op('l3', OutboxOp.deleteExpense, targetId: 'e-del'),
        _op(
          'l4',
          OutboxOp.updateExpense,
          targetId: 'e-conflict',
          conflict: OutboxConflict(
              reason: 'EXPENSE_LOCKED', status: 409, message: 'khóa', server: null, at: DateTime.utc(2026)),
        ),
      ],
      dead: [_op('l5', OutboxOp.createExpense)],
    );

    expect(queue.apply(_server('e-edit')).title, 'Tên đã sửa');
    expect(queue.apply(_server('e-edit')).syncState, SyncState.pending);
    expect(queue.apply(_server('e-del')).syncState, SyncState.pendingDelete);
    expect(queue.apply(_server('e-del')).title, 'Bản máy chủ e-del');
    expect(queue.apply(_server('e-conflict')).syncState, SyncState.conflict);
    expect(queue.apply(_server('e-khac')).syncState, SyncState.synced);
    expect(queue.creates.single.syncState, SyncState.dead);
  });

  test('bỏ qua thao tác của nhóm thường, nhóm chưa có trên máy, và thao tác đã bỏ', () {
    final queue = build([
      _op('l6', OutboxOp.createExpense, groupId: 'g-nhom-thuong'),
      _op('l7', OutboxOp.createExpense, discard: 'người dùng bỏ'),
    ]);

    expect(queue.creates, isEmpty);
  });
}
