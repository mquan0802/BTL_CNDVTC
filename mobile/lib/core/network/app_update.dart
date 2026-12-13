import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';

/// Máy chủ báo app quá cũ (426). Khác null thì main.dart thay cả app bằng màn bắt cập nhật.
typedef UpdateRequired = ({String? updateUrl});

class UpdateRequiredNotifier extends Notifier<UpdateRequired?> {
  @override
  UpdateRequired? build() => null;

  void set(UpdateRequired value) => state = value;
}

final updateRequiredProvider =
    NotifierProvider<UpdateRequiredNotifier, UpdateRequired?>(UpdateRequiredNotifier.new);

/// Máy chủ đang bảo trì (503 `MAINTENANCE`): giữ lời nhắn từ máy chủ. Khác null thì main.dart
/// thay cả app bằng màn bảo trì — bật/tắt bằng biến môi trường backend, không cần build lại app.
class MaintenanceNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String message) => state = message;
}

final maintenanceProvider = NotifierProvider<MaintenanceNotifier, String?>(MaintenanceNotifier.new);

/// Gửi số build trong mọi request; máy chủ trả 426 thì báo [onUpdateRequired],
/// trả 503 `MAINTENANCE` thì báo [onMaintenance].
///
/// Không có mạng thì không có 426/503 → app vẫn mở và dùng dữ liệu ngoại tuyến bình thường.
/// Bản web tải lại là có bản mới nên không gửi header.
class AppVersionInterceptor extends Interceptor {
  AppVersionInterceptor(this.onUpdateRequired, {this.onMaintenance, this.buildNumber = AppConfig.buildNumber});

  final void Function(UpdateRequired) onUpdateRequired;
  final void Function(String message)? onMaintenance;
  final String buildNumber;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (buildNumber.isNotEmpty && !kIsWeb) options.headers['x-app-build'] = buildNumber;
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final response = err.response;
    if (response?.statusCode == 426) {
      final data = response!.data;
      final details = data is Map ? data['details'] : null;
      onUpdateRequired((updateUrl: details is Map ? details['updateUrl'] as String? : null));
    }
    // Chỉ khoá app khi đúng mã MAINTENANCE — 503 khác (Render khởi động, proxy lỗi) chỉ là lỗi thường.
    final data = response?.data;
    if (response?.statusCode == 503 && data is Map && data['errorCode'] == 'MAINTENANCE') {
      final message = data['message'];
      onMaintenance?.call(message is String && message.isNotEmpty ? message : AppConfig.maintenanceMessage);
    }
    handler.next(err);
  }
}
