import 'package:dio/dio.dart';

import '../network/api_exception.dart';

sealed class AppFailure implements Exception {
  const AppFailure({this.message});

  final String? message;

  factory AppFailure.fromDio(Object error) {
    if (error is DioException && error.error is AppFailure) {
      return error.error! as AppFailure;
    }

    if (error is DioException && error.error is ApiException) {
      final apiError = error.error! as ApiException;
      if (apiError.isNetworkError) {
        return NetworkFailure(apiError.message);
      }
      if (apiError.isUnauthorized) {
        // 401 ở chính API đăng nhập là sai email/mật khẩu (câu của server), không phải "phiên hết hạn".
        return error.requestOptions.path.contains('/auth/') ? AuthFailure(apiError.message) : const AuthFailure();
      }
      if (apiError.statusCode >= 400 && apiError.statusCode < 500) {
        return ValidationFailure(
          apiError.message,
          fieldErrors: _fieldErrors(apiError.details),
        );
      }
      return ServerFailure(apiError.errorCode, apiError.message);
    }

    // Lỗi không đi qua API (lỗi nền tảng, lỗi lập trình): không hiện chuỗi kỹ thuật cho người dùng.
    return const UnknownFailure();
  }
}

/// Câu báo lỗi hiển thị được cho người dùng, từ bất kỳ lỗi nào — không bao giờ là chuỗi kỹ thuật.
String userMessage(Object error) => AppFailure.fromDio(error).message ?? 'Đã có lỗi xảy ra, vui lòng thử lại';

class UnknownFailure extends AppFailure {
  const UnknownFailure() : super(message: 'Đã có lỗi xảy ra, vui lòng thử lại');
}

class NetworkFailure extends AppFailure {
  const NetworkFailure([String? message])
      : super(message: message ?? 'Không thể kết nối máy chủ');
}

class ServerFailure extends AppFailure {
  const ServerFailure(this.code, String message) : super(message: message);

  final String code;
}

class ValidationFailure extends AppFailure {
  const ValidationFailure(
    String message, {
    this.fieldErrors = const <String, String>{},
  }) : super(message: message);

  final Map<String, String> fieldErrors;
}

class AuthFailure extends AppFailure {
  const AuthFailure([String? message])
      : super(message: message ?? 'Phiên đăng nhập đã hết hạn');
}

Map<String, String> _fieldErrors(Object? details) {
  if (details is! List) return const <String, String>{};

  return <String, String>{
    for (final item in details)
      if (item is Map<String, dynamic> && item['field'] is String)
        item['field'] as String: item['reason'] as String? ?? 'Giá trị không hợp lệ',
  };
}
