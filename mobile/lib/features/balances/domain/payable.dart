/// Một dòng "Bạn cần trả" (spec 2026-11-14): mình nợ [displayName] số [amount] trong nhóm [groupName].
class Payable {
  const Payable({
    required this.groupId,
    required this.groupName,
    required this.memberId,
    required this.displayName,
    required this.avatarUrl,
    required this.amount,
  });

  factory Payable.fromJson(Map<String, dynamic> json) => Payable(
        groupId: json['groupId'] as String,
        groupName: json['groupName'] as String,
        memberId: json['memberId'] as String,
        displayName: json['displayName'] as String,
        avatarUrl: json['avatarUrl'] as String?,
        amount: json['amount'] as String,
      );

  final String groupId;
  final String groupName;

  /// `group_members.id` của người nhận.
  final String memberId;
  final String displayName;
  final String? avatarUrl;

  /// MoneyString nguyên dương.
  final String amount;
}

class PayablePage {
  const PayablePage({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
    required this.totalAmount,
  });

  factory PayablePage.fromJson(Map<String, dynamic> json) => PayablePage(
        items: (json['items'] as List<dynamic>).map((e) => Payable.fromJson(e as Map<String, dynamic>)).toList(),
        page: json['page'] as int,
        limit: json['limit'] as int,
        total: json['total'] as int,
        totalAmount: json['totalAmount'] as String,
      );

  final List<Payable> items;
  final int page;
  final int limit;
  final int total;

  /// Tổng tiền trên mọi trang (MoneyString).
  final String totalAmount;

  /// Không nợ ai vẫn tính là 1 trang để thanh phân trang hiện "Trang 1 / 1".
  int get pageCount => total == 0 ? 1 : (total + limit - 1) ~/ limit;
}
