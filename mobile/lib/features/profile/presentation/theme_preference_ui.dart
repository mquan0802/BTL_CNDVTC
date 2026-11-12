import 'package:flutter/material.dart';

import '../domain/theme_preference.dart';

/// Phần giao diện của [ThemePreference] — tách khỏi domain để domain không phụ thuộc Flutter.
extension ThemePreferenceUi on ThemePreference {
  /// `ThemeMode.system` để `MaterialApp` tự đổi theo độ sáng của máy, không cần khởi động lại.
  ThemeMode get themeMode => switch (this) {
        ThemePreference.light => ThemeMode.light,
        ThemePreference.dark => ThemeMode.dark,
        ThemePreference.system => ThemeMode.system,
      };

  IconData get icon => switch (this) {
        ThemePreference.light => Icons.light_mode_outlined,
        ThemePreference.dark => Icons.dark_mode_outlined,
        ThemePreference.system => Icons.brightness_auto_outlined,
      };
}
