import 'dart:ui';

/// Bảng màu chủ đạo admin được chọn — phải khớp `contracts/app-colors.json` (có test). Phần tử đầu là mặc định.
const appPrimaryColors = <({String hex, String label})>[
  (hex: '#4CAF50', label: 'Xanh lá'),
  (hex: '#26A69A', label: 'Xanh ngọc'),
  (hex: '#42A5F5', label: 'Xanh dương'),
  (hex: '#5C6BC0', label: 'Chàm'),
  (hex: '#AB47BC', label: 'Tím'),
  (hex: '#EC407A', label: 'Hồng'),
  (hex: '#FFA726', label: 'Cam'),
  (hex: '#8D6E63', label: 'Nâu'),
  (hex: '#9CCC65', label: 'Xanh nõn chuối'),
  (hex: '#C8E6C9', label: 'Xanh bạc hà'),
  (hex: '#B2DFDB', label: 'Xanh sữa'),
  (hex: '#B2EBF2', label: 'Xanh lơ nhạt'),
  (hex: '#BBDEFB', label: 'Xanh trời nhạt'),
];

/// `#RRGGBB` → màu đặc.
Color colorFromHex(String hex) => Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));

/// Cấu hình chung do admin đặt (`GET /app-settings`): tên, logo, màu chủ đạo.
class AppSettings {
  const AppSettings({required this.appName, required this.logoUrl, required this.primaryColor});

  static final defaults = AppSettings(
    appName: 'Quản lý chi tiêu nhóm',
    logoUrl: null,
    primaryColor: appPrimaryColors.first.hex,
  );

  final String appName;
  final String? logoUrl;

  /// Luôn là một mã trong [appPrimaryColors].
  final String primaryColor;

  Color get seedColor => colorFromHex(primaryColor);

  /// Máy chủ mới hơn app có thể trả màu app chưa biết — khi đó dùng màu mặc định thay vì vỡ.
  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final color = json['primaryColor'] as String?;
    return AppSettings(
      appName: json['appName'] as String? ?? defaults.appName,
      logoUrl: json['logoUrl'] as String?,
      primaryColor: appPrimaryColors.any((c) => c.hex == color) ? color! : defaults.primaryColor,
    );
  }

  Map<String, dynamic> toJson() => {'appName': appName, 'logoUrl': logoUrl, 'primaryColor': primaryColor};
}
