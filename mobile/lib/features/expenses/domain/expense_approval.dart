import '../data/expenses_service.dart';

/// Trạng thái còn chờ mọi người trả lời — chưa tính vào số dư (ĐT-03).
const awaitingApprovalStatuses = {'PENDING_APPROVAL', 'REJECTED'};

/// ĐT-01/ĐT-02, khớp `requiredApprovers` + `initialDecisions` + `deriveStatus` ở backend: trạng thái máy tự gán cho
/// khoản tạo/sửa tiền khi chưa có phản hồi máy chủ. Lệch backend thì số dư trên máy lệch tới lượt đồng bộ sau.
String approvalStatusFor({
  required String paidByMemberId,
  required Map<String, String> shares,
  required String? creatorMemberId,
}) {
  final approvers = {
    paidByMemberId,
    for (final e in shares.entries)
      if (BigInt.parse(e.value) > BigInt.zero) e.key,
  };
  return approvers.every((id) => id == creatorMemberId) ? 'ACTIVE' : 'PENDING_APPROVAL';
}

/// Tôi được bấm Đồng thuận / Không đồng thuận (ĐT-04): có dòng của tôi và khoản chưa đủ đồng thuận.
bool canDecide(ExpenseSummary e, String? myMemberId) =>
    myMemberId != null &&
    awaitingApprovalStatuses.contains(e.status) &&
    e.approvals.any((a) => a.memberId == myMemberId);

/// Khoản đang chờ đúng tôi trả lời — đếm cho banner, nhãn "Chờ bạn đồng thuận".
bool awaitsMyDecision(ExpenseSummary e, String? myMemberId) =>
    canDecide(e, myMemberId) && e.approvals.any((a) => a.memberId == myMemberId && a.decision == 'PENDING');
