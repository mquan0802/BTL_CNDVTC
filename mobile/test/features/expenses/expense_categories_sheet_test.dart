import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/features/expenses/data/expense_categories_service.dart';
import 'package:group_expense/features/expenses/presentation/expense_categories_sheet.dart';

/// Service giả giữ danh sách trong bộ nhớ và ghi lại các lệnh đã gọi.
class _FakeService extends ExpenseCategoriesService {
  _FakeService() : super(dio: Dio());

  final items = <ExpenseCategory>[const ExpenseCategory(id: 'c1', name: 'Tiền nhà')];
  final calls = <String>[];

  @override
  Future<List<ExpenseCategory>> list(String groupId) async => [...items];

  @override
  Future<void> create(String groupId, String name) async {
    calls.add('create:$name');
    items.add(ExpenseCategory(id: 'c${items.length + 1}', name: name));
  }

  @override
  Future<void> delete(String groupId, String categoryId) async {
    calls.add('delete:$categoryId');
    items.removeWhere((c) => c.id == categoryId);
  }
}

class _Online extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.online;
}

class _DeviceOnline extends DeviceOnlineNotifier {
  @override
  bool build() => true;
}

void main() {
  testWidgets('thêm danh mục rồi xóa (có xác nhận) → gọi đúng API, danh sách tải lại', (tester) async {
    final service = _FakeService();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        expenseCategoriesServiceProvider.overrideWithValue(service),
        groupCategoriesProvider('g1').overrideWith((ref) => ref.watch(expenseCategoriesServiceProvider).list('g1')),
        networkStatusProvider.overrideWith(_Online.new),
        deviceOnlineProvider.overrideWith(_DeviceOnline.new),
      ],
      child: const MaterialApp(home: Scaffold(body: ExpenseCategoriesSheet(groupId: 'g1'))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Tiền nhà'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('category-name-field')), '  Ăn uống ');
    await tester.tap(find.text('Thêm'));
    await tester.pumpAndSettle();
    expect(service.calls, ['create:Ăn uống']);
    expect(find.text('Ăn uống'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byKey(const Key('category-c1')), matching: find.byTooltip('Xóa')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Không có danh mục'), findsOneWidget);
    await tester.tap(find.text('Xóa'));
    await tester.pumpAndSettle();

    expect(service.calls, ['create:Ăn uống', 'delete:c1']);
    expect(find.text('Tiền nhà'), findsNothing);
  });
}
