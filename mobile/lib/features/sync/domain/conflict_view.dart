import '../../../core/format/formatters.dart';
import '../../../core/offline/queue/outbox_store.dart';

enum ConflictAction {
  merge('Gộp tay'),
  compensate('Tạo khoản bù'),
  resend('Gửi lại'),
  keepServer('Giữ bản máy chủ'),
  discard('Bỏ');

  const ConflictAction(this.label);
  final String label;
}

class ConflictAdvice {
  const ConflictAdvice(this.message, this.actions);
  final String message;
  final List<ConflictAction> actions;
}

/// Thông điệp và lối đi tiếp theo lý do — không hiện mã lỗi trần (spec G3-8, Mục 7.3).
ConflictAdvice conflictAdvice(OutboxConflict c, {required bool isDelete, required bool amountDiffers}) {
  if (c.status == 403 || c.status == 404) {
    return const ConflictAdvice('Bạn không còn quyền với khoản chi này.', [ConflictAction.discard]);
  }
  final merge = [if (!isDelete) ConflictAction.merge];
  return switch (c.reason) {
    'EXPENSE_LOCKED' => ConflictAdvice(
        'Nhóm vừa có thanh toán hoàn tất trong lúc bạn ngoại tuyến nên khoản chi đã bị khóa. '
        'Chỉ còn sửa được tiêu đề, mô tả, danh mục, ảnh; phần chênh lệch tiền hãy tạo khoản chi bù.',
        [...merge, if (!isDelete && amountDiffers) ConflictAction.compensate, ConflictAction.keepServer],
      ),
    'INVALID_SPLIT' => ConflictAdvice(
        'Có người chịu đã rời nhóm hoặc phần chia không còn hợp lệ.', [...merge, ConflictAction.keepServer]),
    'INVALID_PAID_BY' => ConflictAdvice('Người trả tiền đã rời nhóm.', [...merge, ConflictAction.keepServer]),
    'GROUP_ARCHIVED' => const ConflictAdvice(
        'Nhóm đã được lưu trữ trong lúc bạn ngoại tuyến. Nhờ trưởng nhóm bỏ lưu trữ rồi gửi lại.',
        [ConflictAction.resend, ConflictAction.keepServer],
      ),
    _ => ConflictAdvice(c.message, [...merge, ConflictAction.resend, ConflictAction.keepServer]),
  };
}

/// Một dòng của bảng so sánh "Máy chủ | Của bạn".
class CompareRow {
  const CompareRow(this.label, this.server, this.mine, {required this.editedByMe});
  final String label;
  final String server;
  final String mine;
  final bool editedByMe;
  bool get differs => server != mine;
}

const _splitLabels = {'EQUAL': 'Chia đều', 'EXACT': 'Số tiền cụ thể', 'PERCENTAGE': 'Phần trăm', 'SHARE': 'Theo suất'};

List<CompareRow> compareRows({
  required Map<String, dynamic> server,
  required OutboxOp op,
  required Map<String, String> memberNames,
}) {
  if (op.op == OutboxOp.deleteExpense) {
    return const [CompareRow('Thao tác', 'Giữ khoản chi', 'Xóa khoản chi', editedByMe: true)];
  }
  final mine = op.preview;
  final body = op.body;
  final money = body.containsKey('amount') || body.containsKey('split') || body.containsKey('paidByMemberId');
  String name(Object? id) => memberNames[id] ?? 'Một thành viên';
  Map<String, String> shares(Map<String, dynamic> json) => {
        for (final s in (json['shares'] as List<dynamic>).cast<Map<String, dynamic>>())
          s['groupMemberId'] as String: s['amount'] as String,
      };
  String date(Map<String, dynamic> json) =>
      formatDateTimeForDisplay(DateTime.parse(json['spentAt'] as String).toLocal());
  final serverShares = shares(server);
  final myShares = shares(mine);
  return [
    CompareRow('Tiêu đề', server['title'] as String, mine['title'] as String, editedByMe: body.containsKey('title')),
    CompareRow('Mô tả', (server['description'] as String?) ?? '—', (mine['description'] as String?) ?? '—',
        editedByMe: body.containsKey('description')),
    CompareRow('Số tiền', formatVndForDisplay(server['amount'] as String), formatVndForDisplay(mine['amount'] as String),
        editedByMe: money),
    CompareRow('Người trả', name(server['paidByMemberId']), name(mine['paidByMemberId']), editedByMe: money),
    CompareRow('Ngày', date(server), date(mine), editedByMe: body.containsKey('spentAt')),
    CompareRow('Kiểu chia', _splitLabels[server['splitType']] ?? '—', _splitLabels[mine['splitType']] ?? '—',
        editedByMe: money),
    for (final id in {...serverShares.keys, ...myShares.keys})
      CompareRow('Phần của ${name(id)}', formatVndForDisplay(serverShares[id] ?? '0'),
          formatVndForDisplay(myShares[id] ?? '0'),
          editedByMe: money),
  ];
}
