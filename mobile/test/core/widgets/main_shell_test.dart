import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/widgets/main_shell.dart';

import '../../support/screen_sizes.dart';

void main() {
  Future<List<int>> pump(WidgetTester tester) async {
    final taps = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: MainShell(currentIndex: 3, onTabChanged: taps.add, child: const SizedBox()),
    ));
    return taps;
  }

  testWidgets('có 5 tab, "Chi riêng" là tab số 3, "Hồ sơ" là số 4', (tester) async {
    final taps = await pump(tester);

    await tester.tap(find.text('Chi riêng'));
    await tester.tap(find.text('Hồ sơ'));

    expect(taps, [3, 4]);
  });

  testWidgets('5 tab không tràn ở máy 320dp', (tester) async {
    useScreen(tester, smallPhone);
    await pump(tester);
  });
}
