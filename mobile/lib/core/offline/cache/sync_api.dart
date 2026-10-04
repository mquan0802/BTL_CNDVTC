import 'package:dio/dio.dart';

import 'sync_models.dart';

/// Gọi `GET /groups/:id/changes` — xem Mục 3.2 của spec G3-6.
class SyncApi {
  SyncApi({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<ChangesPage> getChanges(String groupId, {required int since, int limit = 200}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/groups/$groupId/changes',
      queryParameters: {'since': since, 'limit': limit},
    );
    return ChangesPage.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
}
