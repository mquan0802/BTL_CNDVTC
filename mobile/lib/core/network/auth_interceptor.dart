import 'dart:async';

import 'package:dio/dio.dart';

import '../auth/token_storage.dart';
import '../error/app_failure.dart';

class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required TokenStorage tokenStorage,
    required Dio refreshClient,
    Future<void> Function()? onSessionExpired,
  })  : _tokenStorage = tokenStorage,
        _refreshClient = refreshClient,
        _onSessionExpired = onSessionExpired;

  final TokenStorage _tokenStorage;
  final Dio _refreshClient;

  /// Gọi sau khi đã xoá JWT vì máy chủ khẳng định phiên hết hẳn — không gọi khi chỉ lỗi mạng/5xx.
  final Future<void> Function()? _onSessionExpired;
  Future<String?>? _refreshing;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final accessToken = await _tokenStorage.readAccessToken();
    if (accessToken != null && accessToken.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $accessToken';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final path = err.requestOptions.path;
    final isAuthEndpoint = path.contains('/auth/demo') ||
        path.contains('/auth/google') ||
        path.contains('/auth/login') ||
        path.contains('/auth/refresh') ||
        path.contains('/auth/sign-out');

    if (err.response?.statusCode != 401 ||
        err.requestOptions.extra['authRetry'] == true ||
        isAuthEndpoint) {
      handler.next(err);
      return;
    }

    final String? accessToken;
    try {
      accessToken = await _refreshOnce();
    } on Object catch (refreshError, stackTrace) {
      // Mất mạng, timeout, máy chủ 5xx (Render đang khởi động lại…): refresh token có thể vẫn còn hạn,
      // nên GIỮ token và báo lỗi tạm thời — người dùng thử lại được, không bị đẩy ra màn đăng nhập.
      handler.next(_transient(err, refreshError, stackTrace));
      return;
    }

    // Chỉ khi máy chủ khẳng định refresh token không còn dùng được mới đăng xuất.
    if (accessToken == null) {
      await _tokenStorage.clear();
      try {
        await _onSessionExpired?.call();
      } on Object catch (_) {
        // Việc dọn dẹp hỏng không được giữ request treo — vẫn phải trả AuthFailure.
      }
      handler.reject(_authFailure(err));
      return;
    }

    final request = err.requestOptions;
    request.headers['Authorization'] = 'Bearer $accessToken';
    request.extra['authRetry'] = true;
    try {
      final response = await _retry(request);
      final status = response.statusCode ?? 0;
      if (status >= 400) {
        // refreshClient không ném theo mã HTTP; đẩy lỗi về ErrorInterceptor để ra ApiException như mọi request.
        handler.next(DioException.badResponse(statusCode: status, requestOptions: request, response: response));
      } else {
        handler.resolve(response);
      }
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }

  DioException _transient(DioException original, Object error, StackTrace stackTrace) => error is DioException
      ? DioException(
          requestOptions: original.requestOptions,
          response: error.response,
          type: error.type,
          error: error.error,
          stackTrace: stackTrace,
        )
      : DioException(requestOptions: original.requestOptions, error: error, stackTrace: stackTrace);

  Future<String?> _refreshOnce() {
    final activeRefresh = _refreshing;
    if (activeRefresh != null) return activeRefresh;

    // Một future duy nhất: gắn whenComplete lên một future phụ không ai chờ thì lỗi làm mới thành lỗi không ai bắt.
    final refresh = _refreshToken().whenComplete(() => _refreshing = null);
    _refreshing = refresh;
    return refresh;
  }

  Future<String?> _refreshToken() async {
    final refreshToken = await _tokenStorage.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return null;

    final response = await _refreshClient.post<Map<String, dynamic>>(
      '/auth/refresh',
      data: <String, dynamic>{'refreshToken': refreshToken},
    );
    final status = response.statusCode ?? 0;
    // 401/403: refresh token hết hạn, bị thu hồi hoặc sai chữ ký — phiên thật sự đã hết.
    if (status == 401 || status == 403) return null;
    if (status < 200 || status >= 300) {
      throw DioException.badResponse(statusCode: status, requestOptions: response.requestOptions, response: response);
    }
    final payload = response.data ?? const <String, dynamic>{};
    final data = payload['data'] is Map<String, dynamic>
        ? payload['data'] as Map<String, dynamic>
        : payload;
    final accessToken = data['accessToken'] as String?;
    final nextRefreshToken = data['refreshToken'] as String? ?? refreshToken;

    if (accessToken == null || accessToken.isEmpty) return null;
    await _tokenStorage.save(
      accessToken: accessToken,
      refreshToken: nextRefreshToken,
    );
    return accessToken;
  }

  Future<Response<dynamic>> _retry(RequestOptions request) {
    return _refreshClient.fetch<dynamic>(
      request.copyWith(
        // FormData đã finalize ở lần gửi đầu, gửi lại nguyên bản sẽ ném StateError — phải clone.
        data: request.data is FormData ? (request.data as FormData).clone() : request.data,
        extra: <String, dynamic>{...request.extra, 'authRetry': true},
      ),
    );
  }

  DioException _authFailure(DioException error) => DioException(
        requestOptions: error.requestOptions,
      type: DioExceptionType.unknown,
        error: const AuthFailure(),
      );
}
