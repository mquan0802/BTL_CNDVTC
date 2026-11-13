/// Một người đang nợ mình (spec nhắc nợ cá nhân, Mục 3.2).
class DebtorItem {
  const DebtorItem({
    required this.memberId,
    required this.displayName,
    required this.avatarUrl,
    required this.amount,
    required this.remindedToday,
  });

  factory DebtorItem.fromJson(Map<String, dynamic> json) => DebtorItem(
        memberId: json['memberId'] as String,
        displayName: json['displayName'] as String,
        avatarUrl: json['avatarUrl'] as String?,
        amount: json['amount'] as String,
        remindedToday: json['remindedToday'] as bool,
      );

  final String memberId;
  final String displayName;
  final String? avatarUrl;
  final String amount;
  final bool remindedToday;
}

class DebtorPage {
  const DebtorPage({required this.items, required this.page, required this.limit, required this.total});

  factory DebtorPage.fromJson(Map<String, dynamic> json) => DebtorPage(
        items: (json['items'] as List<dynamic>).map((e) => DebtorItem.fromJson(e as Map<String, dynamic>)).toList(),
        page: json['page'] as int,
        limit: json['limit'] as int,
        total: json['total'] as int,
      );

  final List<DebtorItem> items;
  final int page;
  final int limit;
  final int total;

  /// Không ai nợ vẫn tính là 1 trang để thanh phân trang hiện "Trang 1 / 1".
  int get pageCount => total == 0 ? 1 : (total + limit - 1) ~/ limit;
}

class RemindResult {
  const RemindResult({required this.sent, required this.alreadyReminded, required this.notOwing});

  factory RemindResult.fromJson(Map<String, dynamic> json) {
    List<String> ids(String key) => (json[key] as List<dynamic>).cast<String>();
    return RemindResult(sent: ids('sent'), alreadyReminded: ids('alreadyReminded'), notOwing: ids('notOwing'));
  }

  final List<String> sent;
  final List<String> alreadyReminded;
  final List<String> notOwing;
}

/// Câu báo sau khi gửi — chỉ nêu phần khác 0, để người dùng biết đúng ai đã thật sự nhận tin.
String remindResultMessage(RemindResult r) {
  final parts = [
    if (r.sent.isNotEmpty) 'Đã gửi ${r.sent.length} người',
    if (r.alreadyReminded.isNotEmpty) '${r.alreadyReminded.length} người đã được nhắc trước đó',
    if (r.notOwing.isNotEmpty) '${r.notOwing.length} người đã hết nợ',
  ];
  return parts.isEmpty ? 'Không có ai để nhắc' : parts.join(' · ');
}
