import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:group_expense/main.dart';

void main() {
  testWidgets('Ứng dụng khởi động và hiển thị màn hình tạm', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: GroupExpenseApp()));
    await tester.pumpAndSettle();

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('Số điện thoại hoặc Email'), findsOneWidget);
  });
}
