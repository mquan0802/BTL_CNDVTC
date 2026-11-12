/// Lựa chọn giao diện sáng/tối của người dùng, lưu cùng hồ sơ trên máy.
///
/// `system` đi theo cài đặt sáng/tối của điện thoại và tự đổi ngay khi máy đổi,
/// không cần mở lại ứng dụng.
enum ThemePreference {
  light('Sáng', 'Luôn dùng giao diện sáng'),
  dark('Tối', 'Luôn dùng giao diện tối'),
  system('Theo hệ thống', 'Tự đổi theo cài đặt sáng/tối của máy');

  const ThemePreference(this.label, this.description);

  final String label;
  final String description;

  /// Giá trị lạ (bản lưu hỏng, phiên bản sau thêm lựa chọn mới) rơi về mặc định.
  static ThemePreference fromName(String? name) =>
      values.firstWhere((p) => p.name == name, orElse: () => system);
}
