import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:group_expense/core/auth/token_storage.dart';
import 'package:group_expense/core/format/formatters.dart';
import 'package:group_expense/core/network/auth_interceptor.dart';
import 'package:group_expense/core/widgets/async_value_view.dart';
import 'package:group_expense/core/error/app_failure.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/core/widgets/money_text.dart';

void main() {
  test('formatVndForDisplay preserves large integer precision', () {
    expect(formatVndForDisplay('0'), '0 đ');
    expect(formatVndForDisplay('1000'), '1.000 đ');
    expect(formatVndForDisplay('9007199254740993'), '9.007.199.254.740.993 đ');
  });

  test('formatVndForDisplay đặt dấu trừ trước số, không lẫn vào nhóm nghìn', () {
    expect(formatVndForDisplay('-100000'), '-100.000 đ');
    expect(formatVndForDisplay('-1'), '-1 đ');
  });

  testWidgets('MoneyText and AsyncValueView render shared states', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              MoneyText('9007199254740993'),
              AsyncValueView<String>(
                value: AsyncValue.data('ready'),
                data: Text.new,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('9.007.199.254,7 tr'), findsOneWidget);
    expect(find.text('ready'), findsOneWidget);
  });

  test('AuthInterceptor refreshes once for concurrent unauthorized requests', () async {
    final storage = MemoryTokenStorage(
      accessToken: 'expired',
      refreshToken: 'refresh-1',
    );
    final adapter = RefreshingAdapter();
    final refreshClient = Dio(BaseOptions(baseUrl: 'https://example.test'))
      ..httpClientAdapter = adapter;
    final client = Dio(BaseOptions(baseUrl: 'https://example.test'))
      ..httpClientAdapter = adapter
      ..interceptors.add(
        AuthInterceptor(
          tokenStorage: storage,
          refreshClient: refreshClient,
        ),
      );

    final responses = await Future.wait([
      client.get<void>('/protected'),
      client.get<void>('/protected'),
      client.get<void>('/protected'),
    ]);

    expect(responses, hasLength(3));
    expect(adapter.refreshCalls, 1);
    expect(storage.accessToken, 'fresh-access');
    expect(adapter.retryCalls, 3);
  });

  test('AuthInterceptor clears tokens and returns AuthFailure when refresh fails', () async {
    final storage = MemoryTokenStorage(
      accessToken: 'expired',
      refreshToken: 'refresh-1',
    );
    final client = Dio(BaseOptions(baseUrl: 'https://example.test'))
      ..httpClientAdapter = FailingRefreshAdapter()
      ..interceptors.add(
        AuthInterceptor(
          tokenStorage: storage,
          refreshClient: Dio(
            BaseOptions(
              baseUrl: 'https://example.test',
              validateStatus: (_) => true,
            ),
          )
            ..httpClientAdapter = FailingRefreshAdapter(),
        ),
      );

    await expectLater(
      client.get<void>('/protected'),
      throwsA(
        isA<DioException>().having(
          (error) => error.error,
          'error',
          isA<AuthFailure>(),
        ),
      ),
    );
    expect(storage.accessToken, isNull);
    expect(storage.refreshToken, isNull);
  });

  Dio clientWith(MemoryTokenStorage storage, HttpClientAdapter adapter, {Future<void> Function()? onSessionExpired}) =>
      Dio(BaseOptions(baseUrl: 'https://example.test'))
        ..httpClientAdapter = adapter
        ..interceptors.add(
          AuthInterceptor(
            tokenStorage: storage,
            refreshClient: Dio(BaseOptions(baseUrl: 'https://example.test', validateStatus: (_) => true))
              ..httpClientAdapter = adapter,
            onSessionExpired: onSessionExpired,
          ),
        );

  test('AuthInterceptor: phiên hết hẳn (refresh bị từ chối) → báo onSessionExpired sau khi đã xoá JWT', () async {
    final storage = MemoryTokenStorage(accessToken: 'expired', refreshToken: 'refresh-1');
    String? accessTokenWhenNotified = 'chưa gọi';

    await expectLater(
      clientWith(storage, FailingRefreshAdapter(), onSessionExpired: () async {
        accessTokenWhenNotified = storage.accessToken;
      }).get<void>('/protected'),
      throwsA(isA<DioException>().having((e) => e.error, 'error', isA<AuthFailure>())),
    );
    expect(accessTokenWhenNotified, isNull);
  });

  test('AuthInterceptor: lỗi 5xx lúc làm mới token → KHÔNG báo hết phiên', () async {
    final storage = MemoryTokenStorage(accessToken: 'expired', refreshToken: 'refresh-1');
    var notified = 0;

    await expectLater(
      clientWith(storage, _RefreshStatusAdapter(503), onSessionExpired: () async => notified++).get<void>('/protected'),
      throwsA(isA<DioException>()),
    );
    expect(notified, 0);
  });

  test('AuthInterceptor: máy chủ lỗi 5xx lúc làm mới token thì GIỮ token, không đăng xuất', () async {
    final storage = MemoryTokenStorage(accessToken: 'expired', refreshToken: 'refresh-1');

    await expectLater(
      clientWith(storage, _RefreshStatusAdapter(503)).get<void>('/protected'),
      throwsA(isA<DioException>().having((e) => e.error, 'error', isNot(isA<AuthFailure>()))),
    );
    expect(storage.refreshToken, 'refresh-1');
  });

  test('AuthInterceptor: mất mạng lúc làm mới token thì GIỮ token, không đăng xuất', () async {
    final storage = MemoryTokenStorage(accessToken: 'expired', refreshToken: 'refresh-1');

    await expectLater(
      clientWith(storage, _RefreshOfflineAdapter()).get<void>('/protected'),
      throwsA(isA<DioException>().having((e) => e.error, 'error', isNot(isA<AuthFailure>()))),
    );
    expect(storage.refreshToken, 'refresh-1');
  });

  test('AuthInterceptor: request gửi lại sau khi làm mới mà trả 400 thì báo lỗi, không coi là thành công', () async {
    final storage = MemoryTokenStorage(accessToken: 'expired', refreshToken: 'refresh-1');

    await expectLater(
      clientWith(storage, _RetryRejectedAdapter()).get<void>('/protected'),
      throwsA(isA<DioException>().having((e) => e.response?.statusCode, 'status', 400)),
    );
    expect(storage.accessToken, 'fresh-access');
  });

  test('AuthInterceptor: gửi lại request tải tệp (FormData) sau khi làm mới token thành công', () async {
    final storage = MemoryTokenStorage(accessToken: 'expired', refreshToken: 'refresh-1');
    final adapter = RefreshingAdapter().._protectedFailures = 1;
    final form = FormData.fromMap({'file': MultipartFile.fromBytes([1, 2, 3], filename: 'a.jpg')});

    await clientWith(storage, adapter).post<void>('/upload', data: form);
    expect(adapter.retryCalls, 1);
  });

  test('userMessage: lỗi API và phiên hết hạn ra câu tiếng Việt đọc được', () {
    final apiError = DioException(
      requestOptions: RequestOptions(path: '/'),
      error: const ApiException(statusCode: 409, errorCode: 'X', message: 'Thanh toán đã kết thúc'),
    );
    expect(userMessage(apiError), 'Thanh toán đã kết thúc');
    expect(userMessage(DioException(requestOptions: RequestOptions(path: '/'), error: const AuthFailure())),
        'Phiên đăng nhập đã hết hạn');
  });

  test('AppFailure: lỗi không phải từ API thì hiện câu chung, không lộ chuỗi kỹ thuật', () {
    expect(userMessage(StateError('Bad state: internal detail')), isNot(contains('Bad state')));
    expect(userMessage(const FormatException('raw')), isNot(contains('FormatException')));
  });
}

/// Mọi request được bảo vệ trả 401; `/auth/refresh` trả [status].
class _RefreshStatusAdapter extends RefreshingAdapter {
  _RefreshStatusAdapter(this.status);

  final int status;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.uri.path == '/auth/refresh') return _jsonResponse(<String, dynamic>{'message': 'down'}, status: status);
    return _jsonResponse(<String, dynamic>{'message': 'expired'}, status: 401);
  }
}

class _RefreshOfflineAdapter extends RefreshingAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.uri.path == '/auth/refresh') {
      throw DioException.connectionError(requestOptions: options, reason: 'offline');
    }
    return _jsonResponse(<String, dynamic>{'message': 'expired'}, status: 401);
  }
}

/// Lần đầu 401, làm mới thành công, lần gửi lại bị máy chủ từ chối 400.
class _RetryRejectedAdapter extends RefreshingAdapter {
  bool _first = true;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.uri.path == '/auth/refresh') {
      return _jsonResponse(<String, dynamic>{'accessToken': 'fresh-access', 'refreshToken': 'refresh-2'});
    }
    if (_first) {
      _first = false;
      return _jsonResponse(<String, dynamic>{'message': 'expired'}, status: 401);
    }
    return _jsonResponse(<String, dynamic>{'message': 'Quy tắc không hợp lệ'}, status: 400);
  }
}

class MemoryTokenStorage implements TokenStorage {
  MemoryTokenStorage({this.accessToken, this.refreshToken});

  String? accessToken;
  String? refreshToken;

  @override
  Future<void> clear() async {
    accessToken = null;
    refreshToken = null;
  }

  @override
  Future<String?> readAccessToken() async => accessToken;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> save({
    required String accessToken,
    required String refreshToken,
  }) async {
    this.accessToken = accessToken;
    this.refreshToken = refreshToken;
  }
}

class RefreshingAdapter implements HttpClientAdapter {
  int refreshCalls = 0;
  int retryCalls = 0;
  int _protectedFailures = 3;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.path == '/auth/refresh') {
      refreshCalls++;
      return _jsonResponse(
        <String, dynamic>{
          'accessToken': 'fresh-access',
          'refreshToken': 'refresh-2',
        },
      );
    }

    if (_protectedFailures > 0) {
      _protectedFailures--;
      return _jsonResponse(<String, dynamic>{'message': 'expired'}, status: 401);
    }

    retryCalls++;
    return _jsonResponse(null);
  }

  ResponseBody _jsonResponse(Object? value, {int status = 200}) {
    final body = value == null ? '' : jsonEncode(value);
    return ResponseBody.fromString(
      body,
      status,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }
}

class FailingRefreshAdapter extends RefreshingAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.path == '/auth/refresh') {
      return _jsonResponse(<String, dynamic>{'message': 'invalid refresh'}, status: 401);
    }
    return _jsonResponse(<String, dynamic>{'message': 'expired'}, status: 401);
  }
}
