import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/offline/cache/cached_fetch.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';

/// Danh mục khoản chi của một nhóm — trưởng nhóm quản lý, khoản chi gắn tùy chọn.
class ExpenseCategory {
  const ExpenseCategory({required this.id, required this.name});

  final String id;
  final String name;

  factory ExpenseCategory.fromJson(Map<String, dynamic> json) =>
      ExpenseCategory(id: json['id'] as String, name: json['name'] as String);

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

/// Gọi `/groups/:id/categories`. Xem: mọi thành viên; tạo/đổi tên/xóa: chỉ trưởng nhóm (máy chủ kiểm).
class ExpenseCategoriesService {
  ExpenseCategoriesService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<List<ExpenseCategory>> list(String groupId) async {
    final response = await _dio.get<Map<String, dynamic>>('/groups/$groupId/categories');
    final data = response.data!['data'];
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(ExpenseCategory.fromJson).toList();
  }

  Future<void> create(String groupId, String name) =>
      _dio.post<void>('/groups/$groupId/categories', data: {'name': name});

  Future<void> rename(String groupId, String categoryId, String name) =>
      _dio.patch<void>('/groups/$groupId/categories/$categoryId', data: {'name': name});

  Future<void> delete(String groupId, String categoryId) =>
      _dio.delete<void>('/groups/$groupId/categories/$categoryId');
}

final expenseCategoriesServiceProvider = Provider<ExpenseCategoriesService>(
  (ref) => ExpenseCategoriesService(dio: ref.watch(dioProvider)),
);

/// Danh mục của nhóm, lưu một bản trên máy để form khoản chi vẫn chọn được khi ngoại tuyến.
final groupCategoriesProvider = FutureProvider.autoDispose.family<List<ExpenseCategory>, String>((ref, groupId) async {
  ref.refetchOnReconnect();
  final cached = await fetchWithCache(
    store: ref.watch(localStoreProvider),
    key: 'categories:$groupId',
    fetch: () => ref.watch(expenseCategoriesServiceProvider).list(groupId),
    toJson: (items) => [for (final c in items) c.toJson()],
    fromJson: (json) => [for (final e in json as List<dynamic>) ExpenseCategory.fromJson(e as Map<String, dynamic>)],
  );
  return cached.data;
});
