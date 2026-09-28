import 'dart:async';

import 'package:dio/dio.dart';

import '../auth/token_storage.dart';
import '../error/app_failure.dart';

class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required TokenStorage tokenStorage,
    required Dio refreshClient,
  })  : _tokenStorage = tokenStorage,
        _refreshClient = refreshClient;

  final TokenStorage _tokenStorage;
  final Dio _refreshClient;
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

    try {
      final accessToken = await _refreshOnce();
      if (accessToken == null) {
        await _tokenStorage.clear();
        handler.reject(_authFailure(err));
        return;
      }

      final request = err.requestOptions;
      request.headers['Authorization'] = 'Bearer $accessToken';
      request.extra['authRetry'] = true;
      final response = await _retry(request);
      handler.resolve(response);
    } on DioException catch (refreshError) {
      await _tokenStorage.clear();
      handler.reject(_authFailure(refreshError));
    } on Object catch (error, stackTrace) {
      await _tokenStorage.clear();
      handler.reject(
        DioException(
          requestOptions: err.requestOptions,
          error: AuthFailure(error.toString()),
          stackTrace: stackTrace,
          type: DioExceptionType.unknown,
        ),
      );
    }
  }

  Future<String?> _refreshOnce() {
    final activeRefresh = _refreshing;
    if (activeRefresh != null) return activeRefresh;

    final refresh = _refreshToken();
    _refreshing = refresh;
    refresh.whenComplete(() => _refreshing = null);
    return refresh;
  }

  Future<String?> _refreshToken() async {
    final refreshToken = await _tokenStorage.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return null;

    final response = await _refreshClient.post<Map<String, dynamic>>(
      '/auth/refresh',
      data: <String, dynamic>{'refreshToken': refreshToken},
    );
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
        data: request.data,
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
