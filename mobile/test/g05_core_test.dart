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

    expect(find.text('9.007.199.254.740.993 đ'), findsOneWidget);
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
