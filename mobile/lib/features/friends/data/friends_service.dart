import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

/// Gọi API bạn bè (`/friends`).
class FriendsService {
  FriendsService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// Danh sách bạn đã kết của người dùng hiện tại.
  Future<List<dynamic>> getFriends() async {
    final response = await _dio.get<Map<String, dynamic>>('/friends');
    final payload = response.data ?? const <String, dynamic>{};
    final data = payload['data'];
    return data is List ? data : const [];
  }
}

final friendsServiceProvider = Provider<FriendsService>((ref) {
  return FriendsService(dio: ref.watch(dioProvider));
});

/// Số lượng bạn bè — dùng cho card chia sẻ hồ sơ ở màn Profile.
final friendsCountProvider = FutureProvider<int>((ref) async {
  final friends = await ref.watch(friendsServiceProvider).getFriends();
  return friends.length;
});
