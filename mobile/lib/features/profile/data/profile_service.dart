import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

/// Gọi API hồ sơ người dùng (`/users/me`).
class ProfileService {
  ProfileService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// Lấy thông tin hồ sơ của người dùng đang đăng nhập.
  Future<Map<String, dynamic>> getOwnProfile() async {
    final response = await _dio.get<Map<String, dynamic>>('/users/me');
    return _extractData(response);
  }

  /// Cập nhật tên hiển thị và/hoặc ảnh đại diện.
  Future<Map<String, dynamic>> updateProfile({
    String? displayName,
    String? avatarUrl,
  }) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/users/me',
      data: {
        if (displayName != null) 'displayName': displayName,
        if (avatarUrl != null) 'avatarUrl': avatarUrl,
      },
    );
    return _extractData(response);
  }

  Map<String, dynamic> _extractData(Response<Map<String, dynamic>> response) {
    final payload = response.data ?? const <String, dynamic>{};
    if (payload['data'] is Map<String, dynamic>) {
      return payload['data'] as Map<String, dynamic>;
    }
    return payload;
  }
}

final profileServiceProvider = Provider<ProfileService>((ref) {
  return ProfileService(dio: ref.watch(dioProvider));
});
