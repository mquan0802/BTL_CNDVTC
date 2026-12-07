/// Cấu hình ứng dụng, đọc từ biến truyền vào lúc build.
///
/// Không đặt giá trị cấu hình rải rác trong mã nguồn. Mọi thứ phụ thuộc môi
/// trường (địa chỉ API, thời gian chờ, cờ bật tắt) đều khai báo ở đây.
///
/// Cách chạy với địa chỉ API khác mặc định:
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000/api/v1
class AppConfig {
  const AppConfig._();

  /// Địa chỉ gốc của backend.
  ///
  /// Mặc định trỏ về máy chủ đã deploy trên Render: `https://btl-mobile-app.onrender.com/api/v1`.
  /// Có thể đè bằng biến môi trường khi build/chạy: `--dart-define=API_BASE_URL=...`
  static String get apiBaseUrl {
    const fromEnv = String.fromEnvironment('API_BASE_URL');
    if (fromEnv.isNotEmpty) return fromEnv;

    return 'https://btl-mobile-app.onrender.com/api/v1';
  }

  /// Thời gian chờ kết nối và chờ phản hồi, tính bằng mili giây.
  /// Đặt 45 giây để hỗ trợ Render miễn phí khi máy chủ cần khởi động lại (cold start).
  static const Duration connectTimeout = Duration(seconds: 45);
  static const Duration receiveTimeout = Duration(seconds: 45);

  /// Bật ghi log chi tiết cho tầng mạng. Nên tắt khi build bản phát hành.
  static const bool enableNetworkLog = bool.fromEnvironment(
    'ENABLE_NETWORK_LOG',
    defaultValue: true,
  );

  /// Số build CI (`github.run_number`, CI ghi vào `.env`). Gửi lên máy chủ trong header
  /// `x-app-build` để chặn bản quá cũ. Bản build tay để trống → không gửi, không bị chặn.
  static const String buildNumber = String.fromEnvironment('BUILD_NUMBER');

  /// Bật chế độ bảo trì: chặn toàn bộ app và buộc người dùng thoát.
  ///
  /// Đây là cờ compile-time — bật/tắt cần build lại và phát hành lại app,
  /// không đổi được lúc runtime.
  static const bool maintenanceMode = bool.fromEnvironment(
    'MAINTENANCE_MODE',
    defaultValue: false,
  );

  /// Nội dung hiển thị trên màn hình bảo trì.
  static const String maintenanceMessage = String.fromEnvironment(
    'MAINTENANCE_MESSAGE',
    defaultValue: 'Ứng dụng đang được bảo trì để nâng cấp. Vui lòng quay lại sau.',
  );
}
