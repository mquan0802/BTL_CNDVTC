import '../../expenses/domain/split_method.dart';

const kindExpense = 'EXPENSE';
const kindDebtReminder = 'DEBT_REMINDER';

const cadenceLabels = <String, String>{
  'DAILY': 'Hằng ngày',
  'WEEKLY': 'Hằng tuần',
  'MONTHLY': 'Hằng tháng',
  'YEARLY': 'Hằng năm',
};

String cadenceLabel(String cadence) => cadenceLabels[cadence] ?? cadence;

/// Lịch nhắc nợ không được chạy hằng ngày (spec B1 câu 3) — `DEBT_REMINDER` không tắt được.
List<String> cadencesFor(String kind) =>
    kind == kindDebtReminder ? const ['WEEKLY', 'MONTHLY', 'YEARLY'] : const ['DAILY', 'WEEKLY', 'MONTHLY', 'YEARLY'];

/// Khoản cần xác nhận số tiền không chia theo số tiền cố định: số thật mỗi kỳ khác tổng các phần (Đ-2).
List<SplitMethod> splitMethodsFor({required bool requiresConfirmation}) => requiresConfirmation
    ? SplitMethod.values.where((m) => m != SplitMethod.exact).toList()
    : SplitMethod.values;

String _two(int value) => value.toString().padLeft(2, '0');

/// `YYYY-MM-DD` từ ngày người dùng chọn.
String dateKey(DateTime day) => '${day.year}-${_two(day.month)}-${_two(day.day)}';

/// Ngày + giờ người dùng chọn hiểu là giờ Việt Nam — gửi kèm `+07:00`, không quy đổi theo múi giờ máy.
String vietnamIso(DateTime day, int hour, int minute) => '${dateKey(day)}T${_two(hour)}:${_two(minute)}:00+07:00';

/// Body cho POST (tạo) / PATCH (sửa). `nextRunAt == null` khi sửa = không đổi lịch — gửi lại sẽ làm server
/// tính lại ngày gốc (ví dụ quy tắc ngày 31 đang ở kỳ 28/2 sẽ bị kéo về ngày 28 vĩnh viễn).
/// `endsOn` luôn gửi: `null` = chạy mãi / xoá ngày kết thúc.
Map<String, dynamic> buildRulePayload({
  required bool isCreate,
  required String kind,
  required String title,
  required String cadence,
  required String? nextRunAt,
  required String? endsOn,
  required bool requiresConfirmation,
  required String? amount,
  required String? paidByMemberId,
  required Map<String, dynamic>? split,
}) {
  return {
    if (isCreate) 'kind': kind,
    'title': title.trim(),
    'cadence': cadence,
    if (nextRunAt != null) 'nextRunAt': nextRunAt,
    'endsOn': endsOn,
    if (kind == kindExpense) ...{
      'requiresConfirmation': requiresConfirmation,
      'amount': (amount == null || amount.isEmpty) ? null : amount,
      'paidByMemberId': paidByMemberId,
      'defaultSplit': split,
    },
  };
}

class RecurringRule {
  const RecurringRule({
    required this.id,
    required this.groupId,
    required this.kind,
    required this.title,
    required this.cadence,
    required this.amount,
    required this.defaultSplit,
    required this.paidByMemberId,
    required this.requiresConfirmation,
    required this.nextRunAt,
    required this.endsOn,
    required this.pausedAt,
    required this.pauseReason,
  });

  final String id;
  final String groupId;
  final String kind;
  final String title;
  final String cadence;
  final String? amount;
  final Map<String, dynamic>? defaultSplit;
  final String? paidByMemberId;
  final bool requiresConfirmation;
  final DateTime nextRunAt;
  final String? endsOn;
  final DateTime? pausedAt;
  final String? pauseReason;

  bool get isPaused => pausedAt != null;
  bool get isDebtReminder => kind == kindDebtReminder;

  factory RecurringRule.fromJson(Map<String, dynamic> json) => RecurringRule(
        id: json['id'] as String,
        groupId: json['groupId'] as String,
        kind: json['kind'] as String,
        title: json['title'] as String,
        cadence: json['cadence'] as String,
        amount: json['amount'] as String?,
        defaultSplit: json['defaultSplit'] as Map<String, dynamic>?,
        paidByMemberId: json['paidByMemberId'] as String?,
        requiresConfirmation: json['requiresConfirmation'] as bool? ?? true,
        nextRunAt: DateTime.parse(json['nextRunAt'] as String),
        endsOn: json['endsOn'] as String?,
        pausedAt: json['pausedAt'] == null ? null : DateTime.parse(json['pausedAt'] as String),
        pauseReason: json['pauseReason'] as String?,
      );
}

/// Một kỳ trong lịch sử của quy tắc.
class RecurringRun {
  const RecurringRun({required this.id, required this.scheduledFor, required this.status, required this.expenseId});

  final String id;
  final DateTime scheduledFor;
  final String status;
  final String? expenseId;

  factory RecurringRun.fromJson(Map<String, dynamic> json) => RecurringRun(
        id: json['id'] as String,
        scheduledFor: DateTime.parse(json['scheduledFor'] as String),
        status: json['status'] as String,
        expenseId: json['expenseId'] as String?,
      );
}

/// Kỳ đang chờ chính mình (người phụ trách) nhập số tiền thực tế.
class PendingRecurringRun {
  const PendingRecurringRun({
    required this.id,
    required this.ruleId,
    required this.groupId,
    required this.title,
    required this.periodKey,
    required this.scheduledFor,
    required this.amount,
  });

  final String id;
  final String ruleId;
  final String groupId;
  final String title;
  final String periodKey;
  final DateTime scheduledFor;

  /// Số tiền của quy tắc — số gợi ý điền sẵn khi nhập.
  final String? amount;

  factory PendingRecurringRun.fromJson(Map<String, dynamic> json) => PendingRecurringRun(
        id: json['id'] as String,
        ruleId: json['ruleId'] as String,
        groupId: json['groupId'] as String,
        title: json['title'] as String,
        periodKey: json['periodKey'] as String,
        scheduledFor: DateTime.parse(json['scheduledFor'] as String),
        amount: json['amount'] as String?,
      );
}

/// `GET /recurring-rules/pending` trả kỳ chờ của mọi nhóm — banner chỉ hiện của nhóm đang xem.
List<PendingRecurringRun> pendingOfGroup(List<PendingRecurringRun> all, String groupId) =>
    all.where((p) => p.groupId == groupId).toList();

const runStatusLabels = <String, String>{
  'PENDING': 'Chờ nhập số tiền',
  'COMPLETED': 'Đã chạy',
  'SKIPPED': 'Đã bỏ qua',
};
