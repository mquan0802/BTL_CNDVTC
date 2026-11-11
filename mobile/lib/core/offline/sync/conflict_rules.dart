import '../queue/outbox_store.dart';

/// Trường vẫn sửa được trên khoản chi LOCKED (Mục 7.4).
const textOnlyFields = {'title', 'description', 'category', 'receiptUrl'};

/// Mã lỗi cho thấy bản trên máy chủ đã đổi so với `base` — xét tiếp theo quy tắc 7.14.
const _staleCodes = {'VERSION_CONFLICT', 'EXPENSE_LOCKED', 'EXPENSE_DELETED'};

sealed class RejectDecision {
  const RejectDecision();
}

/// Gửi lại trên nền `version` mới của máy chủ.
class ResendOnServer extends RejectDecision {
  const ResendOnServer();
}

/// Bỏ thao tác và ghi nhật ký với [reason] (`DiscardReason`).
class DiscardOp extends RejectDecision {
  const DiscardOp(this.reason);
  final String reason;
}

/// Không quy tắc nào tự quyết được → giữ hai bản cho người dùng xử lý (kiểu git).
class ConflictOp extends RejectDecision {
  const ConflictOp(this.reason);
  final String reason;
}

/// Ba quy tắc của Mục 7.14 sau khi máy chủ từ chối một thao tác sửa/xóa và đã lấy được bản hiện tại [server].
RejectDecision decideAfterReject({
  required OutboxOp op,
  required String code,
  required Map<String, dynamic> server,
}) {
  final isDelete = op.op == OutboxOp.deleteExpense;
  final status = server['status'];
  // Xóa luôn thắng: máy chủ đã xóa thì thao tác sửa không được làm khoản chi "sống lại".
  if (status == 'DELETED') return isDelete ? const ResendOnServer() : const DiscardOp(DiscardReason.deletedOnServer);
  if (!_staleCodes.contains(code)) return ConflictOp(code);
  if (status == 'LOCKED') {
    if (!isDelete && op.body.keys.every(textOnlyFields.contains)) return const ResendOnServer();
    return const ConflictOp('EXPENSE_LOCKED');
  }
  if (isDelete) return const ResendOnServer();
  // Bên sửa sau thắng, theo giờ đã hiệu chỉnh.
  final serverUpdatedAt = DateTime.parse(server['updatedAt'] as String);
  return op.clientTimestamp!.isAfter(serverUpdatedAt)
      ? const ResendOnServer()
      : const DiscardOp(DiscardReason.superseded);
}

const _moneyFields = {'amount', 'paidByMemberId', 'split'};

/// Bản hiển thị sau khi rebase: bản máy chủ, đè đúng nhóm trường thao tác đã đổi (spec G3-8, quyết định 6).
Map<String, dynamic> rebasePreview(
  Map<String, dynamic> server,
  Map<String, dynamic> preview,
  Map<String, dynamic> body,
) =>
    {
      ...server,
      for (final field in const ['title', 'description', 'receiptUrl', 'spentAt'])
        if (body.containsKey(field)) field: preview[field],
      if (body.keys.any(_moneyFields.contains)) ...{
        'amount': preview['amount'],
        'paidByMemberId': preview['paidByMemberId'],
        'splitType': preview['splitType'],
        'shares': preview['shares'],
      },
    };
