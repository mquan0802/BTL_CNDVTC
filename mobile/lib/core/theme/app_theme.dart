import 'package:flutter/material.dart';

/// Chủ đề giao diện dùng chung.
///
/// Màu sắc, kiểu chữ và bo góc khai báo tập trung tại đây. Các màn hình không
/// tự đặt màu cứng mà lấy từ `Theme.of(context)`, nhờ vậy đổi bộ màu một lần
/// là toàn ứng dụng đổi theo, và chế độ tối hoạt động đúng.
class AppTheme {
  const AppTheme._();

  /// [seedColor] là màu chủ đạo admin chọn (cài đặt ứng dụng).
  ///
  /// Material 3 không bao giờ dùng nguyên seed làm `primary`: nó hạ về tông ~40 để chữ trắng đọc được, nên seed sáng
  /// (Xanh nõn chuối #9CCC65) ra xanh rêu #4B662C — người dùng chọn một màu, app hiện màu khác. Cách làm (đã chốt
  /// 2026-11-19): **khối tô màu dùng đúng seed** ([BrandColors.fill] — nút đặc, nút +, công tắc, ô đánh dấu, chỉ báo
  /// tab, thẻ tổng…), chữ trên khối tự chọn đen/trắng; **chữ/biểu tượng màu chủ đạo trên nền trắng vẫn dùng
  /// `colorScheme.primary`** (tông đậm cùng sắc) vì seed sáng làm chữ chỉ đạt ~1,9:1 (chuẩn tối thiểu 4,5:1).
  /// Giao diện sáng dùng biến thể `fidelity` để sắc của `primary`/container bám sát seed; giao diện tối giữ
  /// `tonalSpot` (vốn ra tông nhạt hợp nền tối).
  static ThemeData light(Color seedColor) => _build(Brightness.light, seedColor);
  static ThemeData dark(Color seedColor) => _build(Brightness.dark, seedColor);

  /// Màu nhạt kiểu pastel: sáng hẳn (các màu đậm trong bảng màu đều dưới 0,5).
  static bool isPastel(Color color) => color.computeLuminance() > 0.6;

  static ThemeData _build(Brightness brightness, Color seedColor) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
      dynamicSchemeVariant:
          brightness == Brightness.light ? DynamicSchemeVariant.fidelity : DynamicSchemeVariant.tonalSpot,
    );
    final brand = BrandColors.fromSeed(seedColor);
    WidgetStateProperty<Color?> whenSelected(Color selected) =>
        WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? selected : null);

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      extensions: [brand],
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
          backgroundColor: brand.fill,
          foregroundColor: brand.onFill,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: brand.fill,
        foregroundColor: brand.onFill,
      ),
      // Nút tròn của công tắc: trắng như thường thấy (đen trên rãnh xanh nhạt trông lệch). Màu pastel quá nhạt thì nút
      // trắng chìm vào rãnh — dùng tông đậm cùng sắc.
      switchTheme: SwitchThemeData(
        trackColor: whenSelected(brand.fill),
        thumbColor: whenSelected(isPastel(seedColor) ? colorScheme.primary : Colors.white),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: whenSelected(brand.fill),
        checkColor: WidgetStatePropertyAll(brand.onFill),
      ),
      radioTheme: RadioThemeData(fillColor: whenSelected(brand.fill)),
      tabBarTheme: TabBarThemeData(indicatorColor: brand.fill),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: brand.fill),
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

/// Nền trang hơi xám, thẻ trắng nổi lên trên — lấy từ bảng màu của theme (giao diện tối đảo lại cho thẻ sáng hơn nền).
Color pageColor(ColorScheme c) => c.brightness == Brightness.light ? c.surfaceContainerLow : c.surface;
Color cardColor(ColorScheme c) => c.brightness == Brightness.light ? c.surfaceContainerLowest : c.surfaceContainer;

BoxDecoration cardDecoration(ColorScheme c, {double radius = 16}) => BoxDecoration(
      color: cardColor(c),
      borderRadius: BorderRadius.circular(radius),
      boxShadow: [BoxShadow(color: c.shadow.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 2))],
    );

/// Cặp (nền, chữ) pastel cho avatar chữ cái đầu của thành viên, chọn theo vị trí trong danh sách thành viên.
/// Chữ đậm cùng tông nên đọc được cả ở giao diện tối.
(Color, Color) avatarColors(int index) => _avatarPalette[index % _avatarPalette.length];

const _avatarPalette = [
  (Color(0xFFDCFCE7), Color(0xFF15803D)),
  (Color(0xFFFEF3C7), Color(0xFFB45309)),
  (Color(0xFFEDE9FE), Color(0xFF6D28D9)),
  (Color(0xFFDBEAFE), Color(0xFF1D4ED8)),
  (Color(0xFFFCE7F3), Color(0xFFBE185D)),
];

/// Nền nhạt cho ô icon/avatar trên thẻ trắng: màu chủ đạo pha mờ (primaryContainer của bảng fidelity gần trùng màu đậm).
Color tintColor(ColorScheme c) => c.primary.withValues(alpha: 0.12);

/// Màu chủ đạo **đúng như admin chọn**, cho các khối tô màu ([fill]) và chữ đặt trên khối đó ([onFill] — đen hoặc
/// trắng, bên nào tương phản cao hơn theo WCAG). Widget tự vẽ (thẻ tổng, avatar…) lấy qua [BrandColors.of].
@immutable
class BrandColors extends ThemeExtension<BrandColors> {
  const BrandColors({required this.fill, required this.onFill});

  factory BrandColors.fromSeed(Color seed) => BrandColors(fill: seed, onFill: readableOn(seed));

  final Color fill;
  final Color onFill;

  static BrandColors of(BuildContext context) =>
      Theme.of(context).extension<BrandColors>() ?? BrandColors.fromSeed(Theme.of(context).colorScheme.primary);

  /// Chữ đen hay trắng trên nền [background]: chọn bên có tỉ lệ tương phản WCAG cao hơn.
  static Color readableOn(Color background) {
    final l = background.computeLuminance();
    final onWhite = 1.05 / (l + 0.05);
    final onBlack = (l + 0.05) / 0.05;
    return onBlack > onWhite ? const Color(0xFF1B1B1B) : Colors.white;
  }

  @override
  BrandColors copyWith({Color? fill, Color? onFill}) =>
      BrandColors(fill: fill ?? this.fill, onFill: onFill ?? this.onFill);

  @override
  BrandColors lerp(BrandColors? other, double t) => other == null
      ? this
      : BrandColors(fill: Color.lerp(fill, other.fill, t)!, onFill: Color.lerp(onFill, other.onFill, t)!);
}
