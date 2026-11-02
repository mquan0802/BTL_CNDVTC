/// Hành động người dùng chọn cho một khoản chi bị máy chủ từ chối (spec G3-7, Mục 5.3).
enum DeadLetterAction {
  resend('Gửi lại'),
  editAndResend('Sửa và gửi lại'),
  discard('Bỏ');

  const DeadLetterAction(this.label);

  final String label;
}

class DeadLetterAdvice {
  const DeadLetterAdvice(this.message, this.actions, {this.hint});

  final String message;
  final String? hint;
  final List<DeadLetterAction> actions;
}

DeadLetterAdvice adviceFor({int? status, String? code, String? serverMessage}) {
  if (status == 403) return const DeadLetterAdvice('Bạn không còn là thành viên nhóm này', [DeadLetterAction.discard]);
  if (status == 404) return const DeadLetterAdvice('Nhóm không còn tồn tại', [DeadLetterAction.discard]);
  switch (code) {
    case 'GROUP_ARCHIVED':
      return const DeadLetterAdvice(
        'Nhóm đã được lưu trữ trong lúc bạn ngoại tuyến',
        [DeadLetterAction.resend, DeadLetterAction.discard],
        hint: 'Nhờ chủ nhóm bỏ lưu trữ rồi gửi lại.',
      );
    case 'INVALID_PAID_BY':
      return const DeadLetterAdvice(
        'Người trả tiền đã rời nhóm',
        [DeadLetterAction.editAndResend, DeadLetterAction.discard],
        hint: 'Chọn người trả khác rồi gửi lại.',
      );
    case 'INVALID_SPLIT':
      return const DeadLetterAdvice(
        'Có người chịu đã rời nhóm hoặc phần chia không còn hợp lệ',
        [DeadLetterAction.editAndResend, DeadLetterAction.discard],
        hint: 'Sửa phần chia rồi gửi lại.',
      );
  }
  if (status == 400) {
    return DeadLetterAdvice(
      'Dữ liệu không hợp lệ: ${serverMessage ?? ''}',
      const [DeadLetterAction.editAndResend, DeadLetterAction.discard],
    );
  }
  return DeadLetterAdvice(serverMessage ?? 'Máy chủ từ chối khoản chi này', DeadLetterAction.values);
}
