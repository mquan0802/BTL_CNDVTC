import 'expense_approval.dart';

/// Giá trị đầy đủ của form khoản chi, đúng shape `UpdateExpenseDto` (kèm `shares` đã tính để so phần chia).
typedef ExpenseFormValues = ({
  String title,
  String description,
  String amount,
  String paidByMemberId,
  String spentAt,
  String? receiptUrl,
  String? categoryId,
  String splitType,
  Map<String, dynamic> split,
  Map<String, String> shares,
});

Map<String, String> sharesOf(Map<String, dynamic> json) => {
      for (final s in (json['shares'] as List<dynamic>).cast<Map<String, dynamic>>())
        s['groupMemberId'] as String: s['amount'] as String,
    };

bool _sameShares(Map<String, String> a, Map<String, String> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

/// Body PATCH chỉ gồm phần khác [base] (spec G3-8, quyết định 6). Đổi bất kỳ gì về tiền thì gửi trọn
/// amount + người trả + split: máy chủ bắt buộc có split khi đổi tiền của khoản PERCENTAGE/SHARE.
Map<String, dynamic> diffExpenseUpdate(Map<String, dynamic> base, ExpenseFormValues form) {
  final body = <String, dynamic>{};
  if (form.title != base['title']) body['title'] = form.title;
  if (form.description != ((base['description'] as String?) ?? '')) body['description'] = form.description;
  if (form.receiptUrl != null && form.receiptUrl != base['receiptUrl']) body['receiptUrl'] = form.receiptUrl;
  // null = gỡ danh mục (DTO máy chủ nhận null).
  if (form.categoryId != base['categoryId']) body['category'] = form.categoryId;
  if (!DateTime.parse(form.spentAt).isAtSameMomentAs(DateTime.parse(base['spentAt'] as String))) {
    body['spentAt'] = form.spentAt;
  }
  final moneyChanged = form.amount != base['amount'] ||
      form.paidByMemberId != base['paidByMemberId'] ||
      form.splitType != base['splitType'] ||
      !_sameShares(form.shares, sharesOf(base));
  if (moneyChanged) {
    body.addAll({'amount': form.amount, 'paidByMemberId': form.paidByMemberId, 'split': form.split});
  }
  return body;
}

/// Bản hiển thị của khoản chi sau khi sửa: gốc + giá trị form. Đổi tiền/chia/người trả → chờ đồng thuận lại
/// (ĐT-07); danh sách đồng thuận cũ bỏ đi, lượt đồng bộ sau lấy bản máy chủ.
Map<String, dynamic> previewForUpdate(Map<String, dynamic> base, ExpenseFormValues form, {String? creatorMemberId}) {
  final moneyChanged = diffExpenseUpdate(base, form).containsKey('amount');
  return {
    ...base,
    'title': form.title,
    'description': form.description.isEmpty ? null : form.description,
    'amount': form.amount,
    'paidByMemberId': form.paidByMemberId,
    'spentAt': form.spentAt,
    'receiptUrl': form.receiptUrl ?? base['receiptUrl'],
    'categoryId': form.categoryId,
    'splitType': form.splitType,
    'shares': [
      for (final e in form.shares.entries) {'groupMemberId': e.key, 'amount': e.value},
    ],
    if (moneyChanged)
      'status': approvalStatusFor(
          paidByMemberId: form.paidByMemberId, shares: form.shares, creatorMemberId: creatorMemberId),
    if (moneyChanged) 'approvals': const <Map<String, dynamic>>[],
  };
}
