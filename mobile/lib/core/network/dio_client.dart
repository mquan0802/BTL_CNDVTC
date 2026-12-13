import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/notifications/push/push_registrar.dart';
import '../auth/auth_service.dart';
import '../config/app_config.dart';
import '../logging/app_logger.dart';
import '../auth/token_storage.dart';
import '../router/app_router.dart';
import 'api_exception.dart';
import 'app_update.dart';
import 'auth_interceptor.dart';
import '../offline/cache/network_status.dart';
import '../offline/sync/clock_offset.dart';

/// Provider cấp đối tượng Dio dùng chung cho toàn ứng dụng.
///
/// Mọi repository đều lấy Dio qua provider này thay vì tự tạo mới, để tất cả
/// request đều đi qua cùng một bộ interceptor (ghi log, gắn mã truy vết,
/// chuyển lỗi thành ApiException).
// Kiểu ghi tường minh: dioProvider → pushRegistrarProvider → notificationsApiProvider → dioProvider là một
// vòng phụ thuộc lúc biên dịch (chỉ đọc lúc chạy, khi phiên hết), Dart không tự suy kiểu qua vòng được.
final Provider<Dio> dioProvider = Provider<Dio>((ref) {
  final tokenStorage = SecureTokenStorage();
  final dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: AppConfig.connectTimeout,
      receiveTimeout: AppConfig.receiveTimeout,
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
      // Không tự ném lỗi theo mã HTTP; việc đó do ErrorInterceptor xử lý
      // để mọi lỗi đều ra cùng một kiểu ApiException.
      validateStatus: (status) => status != null && status < 400,
    ),
  );

  // Đặt trước các interceptor khác để thấy DioException gốc (trạng thái mạng dựa vào loại lỗi).
  dio.interceptors.add(NetworkStatusInterceptor((status) => ref.read(networkStatusProvider.notifier).set(status)));
  // Gửi số build; máy chủ trả 426 (app cũ) / 503 MAINTENANCE thì main.dart thay cả app bằng màn chặn.
  dio.interceptors.add(AppVersionInterceptor(
    (value) => ref.read(updateRequiredProvider.notifier).set(value),
    onMaintenance: (message) => ref.read(maintenanceProvider.notifier).set(message),
  ));
  // Độ lệch giờ máy chủ từ header `Date` — cho quy tắc "bên sửa sau thắng" (spec G3-8, Mục 4.3).
  dio.interceptors.add(ClockOffsetInterceptor(ref.read(clockOffsetProvider)));
  if (AppConfig.enableNetworkLog) {
    dio.interceptors.add(_LoggingInterceptor());
  }
  dio.interceptors.add(
    AuthInterceptor(
      tokenStorage: tokenStorage,
      refreshClient: Dio(
        BaseOptions(
          baseUrl: AppConfig.apiBaseUrl,
          connectTimeout: AppConfig.connectTimeout,
          receiveTimeout: AppConfig.receiveTimeout,
          contentType: Headers.jsonContentType,
          responseType: ResponseType.json,
          validateStatus: (_) => true,
        ),
      ),
      // Phiên hết hẳn, phát hiện lúc người dùng mở lại app: thôi nhận push của tài khoản này (trước đó vẫn
      // nhận vì họ chưa đăng xuất) rồi đưa về màn đăng nhập. Đọc provider lúc gọi, không lúc dựng Dio —
      // pushRegistrar phụ thuộc ngược lại vào chính Dio này.
      onSessionExpired: () async {
        await ref.read(pushRegistrarProvider).discardOnSessionExpired();
        ref.invalidate(authStatusProvider);
        ref.read(routerProvider).refresh();
      },
    ),
  );
  dio.interceptors.add(_ErrorInterceptor());

  return dio;
});

/// Hỏi máy chủ lúc mở app xem có đang bảo trì không, để chặn ngay từ khung hình đầu thay vì
/// cho vào app (dữ liệu ngoại tuyến) rồi mới bị chặn ở request đầu tiên. Bảo trì thì
/// [AppVersionInterceptor] bắt 503 và đặt [maintenanceProvider].
///
/// Chờ tối đa 3 giây: mất mạng hay Render đang thức dậy thì vẫn mở app như thường. Request vẫn
/// chạy tiếp sau mốc đó — về muộn mà là 503 MAINTENANCE thì app vẫn bị chặn.
final maintenanceCheckProvider = FutureProvider<void>((ref) async {
  try {
    await ref.read(dioProvider).get<dynamic>('/health/app').timeout(const Duration(seconds: 3));
  } catch (_) {
    // Lỗi gì cũng mở app: chỉ 503 MAINTENANCE mới chặn, và việc đó interceptor đã làm.
  }
});

/// Ghi log mọi request và phản hồi ở môi trường phát triển.
class _LoggingInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    AppLogger.debug(
      '${options.method} ${options.uri}',
      context: 'HTTP',
    );
    handler.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    AppLogger.debug(
      '${response.statusCode} ${response.requestOptions.uri}',
      context: 'HTTP',
    );
    handler.next(response);
  }
}

/// Chuyển mọi DioException thành ApiException.
///
/// Nhờ interceptor này, tầng trên không bao giờ phải biết tới Dio — muốn đổi
/// sang thư viện HTTP khác chỉ cần sửa đúng thư mục này.
class _ErrorInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final apiException = _map(err);

    AppLogger.error(
      apiException.toString(),
      context: 'HTTP',
      error: err,
      stackTrace: err.stackTrace,
    );

    handler.reject(
      DioException(
        requestOptions: err.requestOptions,
        response: err.response,
        type: err.type,
        error: apiException,
      ),
    );
  }

  ApiException _map(DioException err) {
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException.network(
          'Máy chủ phản hồi quá lâu, vui lòng thử lại',
        );
      case DioExceptionType.connectionError:
        return ApiException.network(
          'Không kết nối được máy chủ, kiểm tra lại đường truyền',
        );
      case DioExceptionType.cancel:
        return ApiException.network('Yêu cầu đã bị huỷ');
      default:
        final response = err.response;
        final data = response?.data;
        if (data is Map<String, dynamic>) {
          return ApiException.fromJson(
            data,
            statusCode: response?.statusCode ?? 0,
          );
        }
        return ApiException(
          statusCode: response?.statusCode ?? 0,
          errorCode: 'UNKNOWN_ERROR',
          message: 'Đã có lỗi xảy ra, vui lòng thử lại sau',
        );
    }
  }
}
