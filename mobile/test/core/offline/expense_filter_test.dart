import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/expense_filter.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/features/search/data/expense_search_service.dart';

CachedExpense _e(
  String id,
  String title, {
  String paidBy = 'm1',
  String status = 'ACTIVE',
  String amount = '1000',
  List<String> sharedBy = const ['m1'],
  String? description,
  DateTime? spentAt,
}) =>
    CachedExpense.fromJson({
      'id': id,
      'title': title,
      'description': description,
      'amount': amount,
      'paidByMemberId': paidBy,
      'createdByUserId': 'u1',
      'spentAt': (spentAt ?? DateTime.utc(2026, 9, 1)).toIso8601String(),
      'status': status,
      'shares': [
        for (final m in sharedBy) {'groupMemberId': m, 'amount': '0'},
      ],
    });

void main() {
  test('foldVietnamese bỏ dấu, đ → d, chữ thường', () {
    expect(foldVietnamese('Đà Lạt ĂN TRƯA'), 'da lat an trua');
  });

  test('từ khóa không dấu khớp tiêu đề có dấu và cả mô tả', () {
    final items = [_e('1', 'Ăn trưa Đà Lạt'), _e('2', 'Taxi', description: 'về đà lạt'), _e('3', 'Cà phê')];
    final r = applyExpenseFilter(items, const ExpenseSearchFilter(q: 'da lat'));
    expect(r.map((e) => e.summary.id).toSet(), {'1', '2'});
  });

  test('các điều kiện kết hợp bằng AND, trong một danh sách là OR', () {
    final items = [
      _e('1', 'A', paidBy: 'm1', status: 'LOCKED'),
      _e('2', 'B', paidBy: 'm2', status: 'LOCKED'),
      _e('3', 'C', paidBy: 'm3', status: 'LOCKED'),
      _e('4', 'D', paidBy: 'm1', status: 'ACTIVE'),
    ];
    final r = applyExpenseFilter(
      items,
      const ExpenseSearchFilter(paidByMemberIds: ['m1', 'm2'], statuses: {'LOCKED'}),
    );
    expect(r.map((e) => e.summary.id).toSet(), {'1', '2'});
  });

  test('lọc theo người phải chịu và khoảng ngày (bao gồm hai đầu)', () {
    final items = [
      _e('1', 'A', sharedBy: ['m2'], spentAt: DateTime.utc(2026, 9, 1)),
      _e('2', 'B', sharedBy: ['m3'], spentAt: DateTime.utc(2026, 9, 5)),
      _e('3', 'C', sharedBy: ['m2'], spentAt: DateTime.utc(2026, 9, 10)),
    ];
    final r = applyExpenseFilter(
      items,
      ExpenseSearchFilter(sharedByMemberIds: const ['m2'], from: DateTime.utc(2026, 9, 1), to: DateTime.utc(2026, 9, 5)),
    );
    expect(r.map((e) => e.summary.id).toList(), ['1']);
  });

  test('"Đến ngày" giữ trọn ngày cuối (bộ chọn ngày trả về 00:00)', () {
    final items = [
      _e('1', 'Sáng ngày cuối', spentAt: DateTime(2026, 9, 5, 9)),
      _e('2', 'Tối ngày cuối', spentAt: DateTime(2026, 9, 5, 23, 59)),
      _e('3', 'Ngày kế tiếp', spentAt: DateTime(2026, 9, 6)),
    ];
    final r = applyExpenseFilter(items, ExpenseSearchFilter(to: DateTime(2026, 9, 5)));
    expect(r.map((e) => e.summary.id).toSet(), {'1', '2'});
  });

  test('luôn loại khoản DELETED và sắp mới nhất trước', () {
    final items = [
      _e('a', 'Cũ', spentAt: DateTime.utc(2026, 9, 1)),
      _e('b', 'Mới', spentAt: DateTime.utc(2026, 9, 9)),
      _e('c', 'Đã xóa', status: 'DELETED'),
    ];
    final r = applyExpenseFilter(items, const ExpenseSearchFilter());
    expect(r.map((e) => e.summary.id).toList(), ['b', 'a']);
  });

  test('sumAmounts cộng bằng BigInt không mất chính xác', () {
    final items = [_e('1', 'A', amount: '9007199254740993'), _e('2', 'B', amount: '7')];
    expect(sumAmounts(items), '9007199254741000');
  });
}
