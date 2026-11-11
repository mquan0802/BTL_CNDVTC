import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/sync/conflict_rules.dart';

import '../../support/offline_fakes.dart';

OutboxOp _op(String kind, Map<String, dynamic> body, {DateTime? at}) => OutboxOp(
      localId: 'k',
      op: kind,
      groupId: 'g1',
      ownerUserId: 'u1',
      createdAt: DateTime.utc(2026, 11, 1),
      body: body,
      preview: expenseJson('e1', 'x'),
      targetId: 'e1',
      base: expenseJson('e1', 'x'),
      clientTimestamp: at ?? DateTime.utc(2026, 11, 2),
    );

Map<String, dynamic> _server(String status, {String updatedAt = '2026-11-01T00:00:00.000Z'}) =>
    {...expenseJson('e1', 'srv', status: status), 'version': 2, 'updatedAt': updatedAt};

void main() {
  test('máy chủ đã xóa, thao tác là sửa → bỏ, lý do DELETED_ON_SERVER', () {
    final d = decideAfterReject(
        op: _op(OutboxOp.updateExpense, {'title': 'a'}), code: 'EXPENSE_DELETED', server: _server('DELETED'));
    expect(d, isA<DiscardOp>().having((x) => x.reason, 'reason', DiscardReason.deletedOnServer));
  });

  test('ACTIVE, version lệch, bản trên máy mới hơn → gửi lại; cũ hơn → bỏ SUPERSEDED', () {
    final op = _op(OutboxOp.updateExpense, {'title': 'a'}, at: DateTime.utc(2026, 11, 2));
    expect(decideAfterReject(op: op, code: 'VERSION_CONFLICT', server: _server('ACTIVE')), isA<ResendOnServer>());
    expect(
      decideAfterReject(
          op: op, code: 'VERSION_CONFLICT', server: _server('ACTIVE', updatedAt: '2026-11-03T00:00:00.000Z')),
      isA<DiscardOp>().having((x) => x.reason, 'reason', DiscardReason.superseded),
    );
  });

  test('LOCKED: chỉ đổi tiêu đề/mô tả → gửi lại; đổi tiền hoặc xóa → xung đột EXPENSE_LOCKED', () {
    final locked = _server('LOCKED');
    expect(
        decideAfterReject(
            op: _op(OutboxOp.updateExpense, {'title': 'a', 'description': 'b'}), code: 'EXPENSE_LOCKED', server: locked),
        isA<ResendOnServer>());
    expect(decideAfterReject(op: _op(OutboxOp.updateExpense, {'amount': '1'}), code: 'EXPENSE_LOCKED', server: locked),
        isA<ConflictOp>().having((x) => x.reason, 'reason', 'EXPENSE_LOCKED'));
    expect(decideAfterReject(op: _op(OutboxOp.deleteExpense, const {}), code: 'EXPENSE_LOCKED', server: locked),
        isA<ConflictOp>());
  });

  test('lỗi nghiệp vụ không thuộc quy tắc → xung đột đúng mã lỗi', () {
    expect(
        decideAfterReject(op: _op(OutboxOp.updateExpense, {'amount': '1'}), code: 'INVALID_SPLIT', server: _server('ACTIVE')),
        isA<ConflictOp>().having((x) => x.reason, 'reason', 'INVALID_SPLIT'));
  });

  test('rebasePreview: lấy bản máy chủ, chỉ đè nhóm trường mà thao tác đổi', () {
    final server = {...expenseJson('e1', 'Máy chủ', amount: '50000'), 'description': 'mô tả mới'};
    final preview = {...expenseJson('e1', 'Của tôi', amount: '70000'), 'description': 'cũ'};
    final merged = rebasePreview(server, preview, {'title': 'Của tôi'});
    expect(merged['title'], 'Của tôi');
    expect(merged['amount'], '50000');
    expect(merged['description'], 'mô tả mới');

    final money = rebasePreview(server, preview, {'amount': '70000', 'paidByMemberId': 'm1', 'split': <String, dynamic>{}});
    expect(money['amount'], '70000');
    expect(money['title'], 'Máy chủ');
  });
}
