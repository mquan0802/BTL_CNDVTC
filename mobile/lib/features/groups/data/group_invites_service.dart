import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

class InviteLink {
  const InviteLink({required this.token, required this.deepLink, required this.expiresAt});

  final String token;
  final String deepLink;
  final DateTime? expiresAt;

  factory InviteLink.fromJson(Map<String, dynamic> json) {
    return InviteLink(
      token: json['token'] as String,
      deepLink: json['deepLink'] as String,
      expiresAt: json['expiresAt'] == null ? null : DateTime.parse(json['expiresAt'] as String),
    );
  }
}

class QrInvite {
  const QrInvite({
    required this.id,
    required this.token,
    required this.qrPayload,
    required this.status,
    required this.expiresAt,
    required this.createdAt,
  });

  final String id;
  final String token;
  final String qrPayload;
  final String status;
  final DateTime expiresAt;
  final DateTime createdAt;

  factory QrInvite.fromJson(Map<String, dynamic> json) {
    return QrInvite(
      id: json['id'] as String,
      token: json['token'] as String,
      qrPayload: json['qrPayload'] as String,
      status: json['status'] as String,
      expiresAt: DateTime.parse(json['expiresAt'] as String),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

/// Quản lý lời mời vào nhóm. Xem/chia sẻ deep link: mọi thành viên đang hoạt
/// động; tạo lại link, mã QR: chỉ trưởng nhóm (Mục 7.2).
class GroupInvitesService {
  GroupInvitesService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<InviteLink> getInviteLink(String groupId) async {
    final response = await _dio.get<Map<String, dynamic>>('/groups/$groupId/invite-link');
    return InviteLink.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<InviteLink> rotateInviteLink(String groupId, {DateTime? expiresAt}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/groups/$groupId/invite-link/rotate',
      data: {if (expiresAt != null) 'expiresAt': expiresAt.toIso8601String()},
    );
    return InviteLink.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<List<QrInvite>> listQrInvites(String groupId) async {
    final response = await _dio.get<Map<String, dynamic>>('/groups/$groupId/invite-qrs');
    final data = response.data!['data'];
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(QrInvite.fromJson).toList();
  }

  Future<QrInvite> createQrInvite(String groupId, DateTime expiresAt) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/groups/$groupId/invite-qrs',
      data: {'expiresAt': expiresAt.toIso8601String()},
    );
    return QrInvite.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<void> revokeQrInvite(String groupId, String inviteId) {
    return _dio.post<void>('/groups/$groupId/invite-qrs/$inviteId/revoke');
  }

  /// Yêu cầu vào nhóm đang chờ duyệt — chỉ trưởng nhóm (Mục 7.2).
  Future<List<JoinRequest>> listJoinRequests(String groupId) async {
    final response = await _dio.get<Map<String, dynamic>>('/groups/$groupId/join-requests');
    final data = response.data!['data'];
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(JoinRequest.fromJson).toList();
  }

  Future<void> approveJoinRequest(String groupId, String requestId) {
    return _dio.post<void>('/groups/$groupId/join-requests/$requestId/approve');
  }

  Future<void> rejectJoinRequest(String groupId, String requestId) {
    return _dio.post<void>('/groups/$groupId/join-requests/$requestId/reject');
  }

  /// Xem trước nhóm từ link mời (không cần đăng nhập).
  Future<InvitePreview> previewInvite(String token) async {
    final response = await _dio.get<Map<String, dynamic>>('/invites/$token');
    return InvitePreview.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  /// Nhận lời mời. Trả groupId nếu vào thẳng (nhóm tự duyệt), null nếu đang chờ trưởng nhóm duyệt.
  Future<String?> acceptInvite(String token) async {
    final response = await _dio.post<Map<String, dynamic>>('/invites/$token/accept');
    final data = response.data!['data'] as Map<String, dynamic>;
    return data['status'] == 'JOINED' ? data['groupId'] as String : null;
  }
}

class JoinRequest {
  const JoinRequest({required this.id, required this.displayName, required this.avatarUrl, required this.createdAt});

  final String id;
  final String displayName;
  final String? avatarUrl;
  final DateTime createdAt;

  factory JoinRequest.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>;
    return JoinRequest(
      id: json['id'] as String,
      displayName: user['displayName'] as String,
      avatarUrl: user['avatarUrl'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
    );
  }
}

class InvitePreview {
  const InvitePreview({required this.groupName, required this.memberCount});

  final String groupName;
  final int memberCount;

  factory InvitePreview.fromJson(Map<String, dynamic> json) {
    final group = json['group'] as Map<String, dynamic>;
    return InvitePreview(groupName: group['name'] as String, memberCount: group['memberCount'] as int);
  }
}

final groupInvitesServiceProvider = Provider<GroupInvitesService>((ref) {
  return GroupInvitesService(dio: ref.watch(dioProvider));
});
