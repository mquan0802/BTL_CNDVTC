import '../../groups/data/groups_service.dart';

/// Ba con số trên thẻ số dư Home (spec 2026-11-14 Mục 3). [payable] là số dương.
class BalanceSummary {
  const BalanceSummary({required this.net, required this.receivable, required this.payable});

  /// Tổng số dư = cần nhận − bạn nợ. Chỉ để tham khảo: tiền giữa các nhóm không bù trừ cho nhau.
  final BigInt net;
  final BigInt receivable;
  final BigInt payable;
}

/// `null` khi có nhóm chưa có số dư (máy chủ cũ) — hiện "—" thay vì đoán số.
/// [balanceOf] mặc định lấy `myBalance` máy chủ gửi kèm danh sách nhóm.
BalanceSummary? summarizeBalances(List<GroupSummary> groups, {String? Function(GroupSummary group)? balanceOf}) {
  var receivable = BigInt.zero;
  var payable = BigInt.zero;
  for (final group in groups) {
    final raw = balanceOf == null ? group.myBalance : balanceOf(group);
    if (raw == null) return null;
    final value = BigInt.parse(raw);
    if (value.isNegative) {
      payable -= value;
    } else {
      receivable += value;
    }
  }
  return BalanceSummary(net: receivable - payable, receivable: receivable, payable: payable);
}
