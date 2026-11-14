import 'package:flutter/material.dart';

/// Chủ đề giao diện dùng chung.
///
/// Màu sắc, kiểu chữ và bo góc khai báo tập trung tại đây. Các màn hình không
/// tự đặt màu cứng mà lấy từ `Theme.of(context)`, nhờ vậy đổi bộ màu một lần
/// là toàn ứng dụng đổi theo, và chế độ tối hoạt động đúng.
class AppTheme {
  const AppTheme._();

  /// [seedColor] là màu chủ đạo admin chọn (cài đặt ứng dụng). `fromSeed` dùng biến thể mặc định
  /// `tonalSpot` nên bảng màu sinh ra luôn dịu, kể cả với seed đậm. Nhưng `tonalSpot` ép độ đậm về một mức cố định,
  /// nên seed nhạt (Xanh sữa…) sẽ ra y hệt seed đậm cùng sắc — ở giao diện sáng, seed nhạt dùng `fidelity` để giữ đúng
  /// độ nhạt cho thẻ/chip/nền (nút chính vẫn đủ đậm để đọc). Giao diện tối thì `tonalSpot` vốn đã ra tông nhạt.
  static ThemeData light(Color seedColor) => _build(Brightness.light, seedColor);
  static ThemeData dark(Color seedColor) => _build(Brightness.dark, seedColor);

  /// Màu nhạt kiểu pastel: sáng hẳn (các màu đậm trong bảng màu đều dưới 0,5).
  static bool isPastel(Color color) => color.computeLuminance() > 0.6;

  static ThemeData _build(Brightness brightness, Color seedColor) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
      dynamicSchemeVariant: brightness == Brightness.light && isPastel(seedColor)
          ? DynamicSchemeVariant.fidelity
          : DynamicSchemeVariant.tonalSpot,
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
