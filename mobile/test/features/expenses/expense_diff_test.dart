import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/expenses/domain/expense_diff.dart';

final _base = <String, dynamic>{
  'id': 'e1',
  'title': 'Ăn trưa',
  'description': null,
  'amount': '100000',
  'paidByMemberId': 'm1',
  'spentAt': '2026-11-01T05:00:00.000Z',
  'splitType': 'EQUAL',
  'receiptUrl': null,
  'status': 'ACTIVE',
  'version': 3,
  'shares': [
    {'groupMemberId': 'm1', 'amount': '50000'},
    {'groupMemberId': 'm2', 'amount': '50000'},
  ],
};

ExpenseFormValues _form({
  String title = 'Ăn trưa',
  String description = '',
  String amount = '100000',
  String spentAt = '2026-11-01T05:00:00.000Z',
  Map<String, String>? shares,
  String? categoryId,
}) =>
    (
      title: title,
      description: description,
      amount: amount,
      paidByMemberId: 'm1',
      spentAt: spentAt,
      receiptUrl: null,
      categoryId: categoryId,
      splitType: 'EQUAL',
      split: {
        'kind': 'EQUAL',
        'participants': ['m1', 'm2'],
      },
      shares: shares ?? {'m1': '50000', 'm2': '50000'},
    );

void main() {
  test('không đổi gì → body rỗng (kể cả ngày ghi khác múi giờ nhưng cùng thời điểm)', () {
    expect(diffExpenseUpdate(_base, _form(spentAt: '2026-11-01T12:00:00.000+07:00')), isEmpty);
  });

  test('chỉ đổi tiêu đề và mô tả → body chỉ có hai trường đó', () {
    expect(diffExpenseUpdate(_base, _form(title: 'Ăn tối', description: 'quán X')),
        {'title': 'Ăn tối', 'description': 'quán X'});
  });

  test('đổi số tiền → gửi trọn nhóm tiền (amount, người trả, split)', () {
    final body = diffExpenseUpdate(_base, _form(amount: '120000', shares: {'m1': '60000', 'm2': '60000'}));
    expect(body.keys, unorderedEquals(['amount', 'paidByMemberId', 'split']));
  });

  test('đổi danh mục → chỉ gửi `category`; bỏ danh mục → gửi null để máy chủ gỡ', () {
    expect(diffExpenseUpdate(_base, _form(categoryId: 'c1')), {'category': 'c1'});
    expect(diffExpenseUpdate({..._base, 'categoryId': 'c1'}, _form()), {'category': null});
    expect(diffExpenseUpdate({..._base, 'categoryId': 'c1'}, _form(categoryId: 'c1')), isEmpty);
    expect(previewForUpdate(_base, _form(categoryId: 'c1'))['categoryId'], 'c1');
  });

  test('previewForUpdate giữ id/version của gốc, lấy giá trị form và phần chia (đổi tiền → chờ đồng thuận, ĐT-07)', () {
    final p = previewForUpdate(_base, _form(title: 'Mới', amount: '120000', shares: {'m1': '60000', 'm2': '60000'}));
    expect(p['id'], 'e1');
    expect(p['version'], 3);
    expect(p['status'], 'PENDING_APPROVAL');
    expect(p['title'], 'Mới');
    expect(p['description'], isNull);
    expect(p['shares'], [
      {'groupMemberId': 'm1', 'amount': '60000'},
      {'groupMemberId': 'm2', 'amount': '60000'},
    ]);
  });

  test('previewForUpdate: đổi tiền → PENDING_APPROVAL và xoá approvals cũ; đổi tên → giữ trạng thái', () {
    final base = {
      ..._base,
      'approvals': [
        {'memberId': 'm2', 'decision': 'APPROVED'},
      ],
    };

    final renamed = previewForUpdate(base, _form(title: 'Ăn tối'), creatorMemberId: 'm1');
    expect(renamed['status'], 'ACTIVE');
    expect(renamed['approvals'], isNotEmpty);

    final repriced = previewForUpdate(
      base,
      _form(amount: '200000', shares: {'m1': '100000', 'm2': '100000'}),
      creatorMemberId: 'm1',
    );
    expect(repriced['status'], 'PENDING_APPROVAL');
    expect(repriced['approvals'], isEmpty);
  });
}
