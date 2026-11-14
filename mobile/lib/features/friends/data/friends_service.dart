import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/offline/cache/network_status.dart';

/// Link kết bạn của một tài khoản — tĩnh, dùng lại được, không hết hạn
/// (xem `FriendshipsService.getFriendLinkPreview` ở backend). Là link https tới
/// trang trung gian của backend (`AppLinksController`) để app chat nào cũng bấm
/// được; trang đó chuyển tiếp sang `splitmate://app/friend/<id>` mở app.
String friendShareLink(String userId) => '${AppConfig.apiBaseUrl}/l/friend/$userId';

class Friend {
  const Friend({required this.id, required this.displayName, required this.avatarUrl, this.friendDate});

  final String id;
  final String displayName;
  final String? avatarUrl;

  /// Ngày hai người thành bạn. Null khi lấy từ link xem trước (chưa là bạn).
  final DateTime? friendDate;

  factory Friend.fromJson(Map<String, dynamic> json) {
    final friendDate = json['friendDate'] as String?;
    return Friend(
      id: json['id'] as String,
      displayName: json['displayName'] as String,
      avatarUrl: json['avatarUrl'] as String?,
      friendDate: friendDate == null ? null : DateTime.parse(friendDate).toLocal(),
    );
  }
}

/// Gọi API bạn bè (`/friends`).
class FriendsService {
  FriendsService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// Danh sách bạn đã kết của người dùng hiện tại.
  Future<List<Friend>> getFriends() async {
    final response = await _dio.get<Map<String, dynamic>>('/friends');
    final payload = response.data ?? const <String, dynamic>{};
    final data = payload['data'];
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(Friend.fromJson).toList();
  }

  /// Xem trước tài khoản từ link kết bạn, trước khi gửi lời mời.
  Future<Friend> previewFriendLink(String userId) async {
    final response = await _dio.get<Map<String, dynamic>>('/friends/link/$userId');
    return Friend.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<void> sendFriendRequest(String receiverId) {
    return _dio.post<void>('/friends/requests', data: {'receiverId': receiverId});
  }
}

final friendsServiceProvider = Provider<FriendsService>((ref) {
  return FriendsService(dio: ref.watch(dioProvider));
});

/// Số lượng bạn bè — dùng cho card chia sẻ hồ sơ ở màn Profile.
final friendsCountProvider = FutureProvider<int>((ref) async {
  ref.refetchOnReconnect();
  // Provider sống suốt app: phải đếm lại khi đổi tài khoản (đăng nhập làm mới authStatusProvider),
  // nếu không tài khoản mới thấy số bạn của tài khoản cũ.
  // Chỉ phụ thuộc để được làm mới, không chờ giá trị: đọc phiên lỗi cũng không được làm hỏng số đếm.
  ref.watch(authStatusProvider);
  final friends = await ref.watch(friendsServiceProvider).getFriends();
  return friends.length;
});
