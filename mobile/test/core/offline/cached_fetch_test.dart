import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/core/offline/cache/cached_fetch.dart';

import '../../support/in_memory_local_store.dart';

DioException _apiError(int status) => DioException(
      requestOptions: RequestOptions(path: '/'),
      error: status == 0
          ? ApiException.network('Không kết nối được máy chủ, kiểm tra lại đường truyền')
          : ApiException(statusCode: status, errorCode: 'X', message: 'lỗi $status'),
    );

void main() {
  late InMemoryLocalStore store;
  Future<Cached<List<String>>> fetch(Future<List<String>> Function() load) => fetchWithCache<List<String>>(
        store: store,
        key: 'k',
        fetch: load,
        toJson: (v) => v,
        fromJson: (j) => (j as List<dynamic>).cast<String>(),
      );

  setUp(() => store = InMemoryLocalStore());

  test('tải được: trả dữ liệu mới, không đánh dấu bản lưu, và lưu lại cho lần sau', () async {
    final r = await fetch(() async => ['a', 'b']);

    expect(r.data, ['a', 'b']);
    expect(r.savedAt, isNull);
    expect((await fetch(() => Future.error(_apiError(0)))).data, ['a', 'b']);
  });

  test('mất mạng mà đã có bản lưu: trả bản lưu kèm thời điểm lưu', () async {
    await fetch(() async => ['a']);

    final r = await fetch(() => Future.error(_apiError(0)));

    expect(r.data, ['a']);
    expect(r.savedAt, isNotNull);
  });

  test('máy chủ lỗi 5xx (đang ngủ, sập) cũng dùng bản lưu', () async {
    await fetch(() async => ['a']);

    expect((await fetch(() => Future.error(_apiError(503)))).data, ['a']);
  });

  test('mất mạng mà chưa từng tải được: báo lỗi như cũ', () async {
    await expectLater(fetch(() => Future.error(_apiError(0))), throwsA(isA<DioException>()));
  });

  test('lỗi nghiệp vụ (403, 404…) không che bằng bản lưu', () async {
    await fetch(() async => ['a']);

    await expectLater(fetch(() => Future.error(_apiError(403))), throwsA(isA<DioException>()));
  });
}
