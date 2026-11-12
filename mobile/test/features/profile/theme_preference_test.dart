import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/profile/domain/theme_preference.dart';
import 'package:group_expense/features/profile/presentation/theme_preference_ui.dart';

void main() {
  group('ThemePreference', () {
    test('có đủ 3 lựa chọn Sáng, Tối, Theo hệ thống', () {
      expect(ThemePreference.values.map((p) => p.label), ['Sáng', 'Tối', 'Theo hệ thống']);
    });

    test('fromName đọc đúng tên đã lưu, tên lạ hoặc null về theo hệ thống', () {
      expect(ThemePreference.fromName('dark'), ThemePreference.dark);
      expect(ThemePreference.fromName('light'), ThemePreference.light);
      expect(ThemePreference.fromName('system'), ThemePreference.system);
      expect(ThemePreference.fromName('sepia'), ThemePreference.system);
      expect(ThemePreference.fromName(null), ThemePreference.system);
    });

    test('mỗi lựa chọn ứng với đúng ThemeMode của Flutter', () {
      expect(ThemePreference.light.themeMode, ThemeMode.light);
      expect(ThemePreference.dark.themeMode, ThemeMode.dark);
      expect(ThemePreference.system.themeMode, ThemeMode.system);
    });
  });

  testWidgets('ThemeMode.system đổi theme ngay khi máy đổi sáng/tối, không dựng lại app', (tester) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        darkTheme: ThemeData(brightness: Brightness.dark),
        themeMode: ThemePreference.system.themeMode,
        home: Builder(builder: (context) => Text(Theme.of(context).brightness.name)),
      ),
    );
    expect(find.text('light'), findsOneWidget);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();

    expect(find.text('dark'), findsOneWidget);
  });
}
