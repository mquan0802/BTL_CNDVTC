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

/// Gửi số build trong mọi request; máy chủ trả 426 thì báo [onUpdateRequired].
///
/// Không có mạng thì không có 426 → app vẫn mở và dùng dữ liệu ngoại tuyến bình thường.
/// Bản web tải lại là có bản mới nên không gửi header.
class AppVersionInterceptor extends Interceptor {
  AppVersionInterceptor(this.onUpdateRequired, {this.buildNumber = AppConfig.buildNumber});

  final void Function(UpdateRequired) onUpdateRequired;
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
    handler.next(err);
  }
}
