import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/features/sync/domain/conflict_view.dart';

import '../../support/offline_fakes.dart';

OutboxConflict _c(String reason, {int status = 400}) =>
    OutboxConflict(reason: reason, status: status, message: 'thông điệp máy chủ', server: null, at: DateTime.utc(2026));

void main() {
  test('LOCKED: có Gộp tay, Tạo khoản bù (khi số tiền khác), Giữ bản máy chủ', () {
    final a = conflictAdvice(_c('EXPENSE_LOCKED'), isDelete: false, amountDiffers: true);
    expect(a.message, contains('đã bị khóa'));
    expect(a.actions, [ConflictAction.merge, ConflictAction.compensate, ConflictAction.keepServer]);
    expect(conflictAdvice(_c('EXPENSE_LOCKED'), isDelete: false, amountDiffers: false).actions,
        [ConflictAction.merge, ConflictAction.keepServer]);
  });

  test('LOCKED với thao tác xóa: chỉ Giữ bản máy chủ', () {
    expect(conflictAdvice(_c('EXPENSE_LOCKED'), isDelete: true, amountDiffers: false).actions,
        [ConflictAction.keepServer]);
  });

  test('GROUP_ARCHIVED: Gửi lại, Giữ bản máy chủ; 403/404: chỉ Bỏ; mã lạ: thông điệp máy chủ', () {
    expect(conflictAdvice(_c('GROUP_ARCHIVED'), isDelete: false, amountDiffers: false).actions,
        [ConflictAction.resend, ConflictAction.keepServer]);
    expect(conflictAdvice(_c('FORBIDDEN', status: 403), isDelete: false, amountDiffers: false).actions,
        [ConflictAction.discard]);
    final other = conflictAdvice(_c('WEIRD'), isDelete: false, amountDiffers: false);
    expect(other.message, 'thông điệp máy chủ');
    expect(other.actions, [ConflictAction.merge, ConflictAction.resend, ConflictAction.keepServer]);
  });

  test('bảng so sánh: đánh dấu dòng khác nhau và dòng bạn đã sửa', () {
    final server = {...expenseJson('e1', 'Máy chủ', amount: '50000', shares: {'m1': '50000'}), 'splitType': 'EQUAL'};
    final op = OutboxOp(
      localId: 'k',
      op: OutboxOp.updateExpense,
      groupId: 'g1',
      ownerUserId: 'u1',
      createdAt: DateTime.utc(2026),
      body: {'title': 'Của tôi'},
      preview: {...server, 'title': 'Của tôi'},
      targetId: 'e1',
      base: server,
    );
    final rows = compareRows(server: server, op: op, memberNames: {'m1': 'An'});
    final title = rows.firstWhere((r) => r.label == 'Tiêu đề');
    expect(title.server, 'Máy chủ');
    expect(title.mine, 'Của tôi');
    expect(title.differs, isTrue);
    expect(title.editedByMe, isTrue);
    expect(rows.firstWhere((r) => r.label == 'Người trả').mine, 'An');
    expect(rows.firstWhere((r) => r.label == 'Số tiền').differs, isFalse);
  });
}
