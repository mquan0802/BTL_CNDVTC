import 'package:dio/dio.dart';

import '../../network/api_exception.dart';
import '../storage/local_store.dart';

/// Dữ liệu kèm nguồn: `savedAt == null` là vừa tải từ máy chủ; khác null là bản lưu trên máy từ lúc đó.
class Cached<T> {
  const Cached(this.data, {this.savedAt});

  final T data;
  final DateTime? savedAt;

  bool get fromCache => savedAt != null;
}

/// Tải từ máy chủ và lưu một bản trên máy; mất mạng (hoặc máy chủ 5xx) thì trả bản đã lưu để
/// màn hình vẫn xem được khi offline. Lỗi nghiệp vụ (4xx) không che bằng bản lưu — đó là câu trả
/// lời thật của máy chủ. Box nằm trong `Boxes.cache` nên đổi tài khoản là xóa.
Future<Cached<T>> fetchWithCache<T>({
  required LocalStore store,
  required String key,
  required Future<T> Function() fetch,
  required Object Function(T data) toJson,
  required T Function(Object json) fromJson,
}) async {
  try {
    final data = await fetch();
    await store.putAll(Boxes.apiCache, {
      key: {'savedAt': DateTime.now().toIso8601String(), 'data': toJson(data)},
    });
    return Cached(data);
  } catch (error) {
    if (!_unreachable(error)) rethrow;
    final saved = await store.get(Boxes.apiCache, key);
    if (saved == null) rethrow;
    return Cached(fromJson(saved['data'] as Object), savedAt: DateTime.parse(saved['savedAt'] as String));
  }
}

bool _unreachable(Object error) {
  final api = error is DioException ? error.error : error;
  return api is ApiException && (api.isNetworkError || api.statusCode >= 500);
}
