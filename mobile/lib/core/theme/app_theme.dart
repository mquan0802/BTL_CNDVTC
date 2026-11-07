import 'package:flutter/material.dart';

/// Chủ đề giao diện dùng chung.
///
/// Màu sắc, kiểu chữ và bo góc khai báo tập trung tại đây. Các màn hình không
/// tự đặt màu cứng mà lấy từ `Theme.of(context)`, nhờ vậy đổi bộ màu một lần
/// là toàn ứng dụng đổi theo, và chế độ tối hoạt động đúng.
class AppTheme {
  const AppTheme._();

  /// [seedColor] là màu chủ đạo admin chọn (cài đặt ứng dụng). `fromSeed` dùng biến thể mặc định
  /// `tonalSpot` nên bảng màu sinh ra luôn dịu, kể cả với seed đậm.
  static ThemeData light(Color seedColor) => _build(Brightness.light, seedColor);
  static ThemeData dark(Color seedColor) => _build(Brightness.dark, seedColor);

  static ThemeData _build(Brightness brightness, Color seedColor) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        isDense: true,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
    );
  }
}
