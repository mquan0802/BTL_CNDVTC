import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/widgets/force_update_screen.dart';
import 'package:group_expense/core/widgets/maintenance_screen.dart';

/// Màn chặn toàn app phải dùng được trên mọi màn: điện thoại xoay ngang, chữ phóng to.
void main() {
  for (final (name, screen) in [
    ('bắt cập nhật', const ForceUpdateScreen(updateUrl: 'https://tai.app')),
    ('bảo trì', const MaintenanceScreen()),
  ]) {
    testWidgets('màn $name: điện thoại xoay ngang + chữ 1.5x không tràn, vẫn bấm được nút', (tester) async {
      tester.view.physicalSize = const Size(640, 320);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(640, 320), textScaler: TextScaler.linear(1.5)),
          child: screen,
        ),
      ));

      expect(tester.takeException(), isNull);
      final button = find.byWidgetPredicate((w) => w is ButtonStyleButton);
      await tester.scrollUntilVisible(button, 50, scrollable: find.byType(Scrollable).first);
      expect(tester.getRect(button).bottom, lessThanOrEqualTo(320));
    });
  }
}
