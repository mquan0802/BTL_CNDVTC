import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

class GroupMember {
  const GroupMember({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.avatarUrl,
    required this.role,
    required this.joinedAt,
  });

  final String id;
  final String userId;
  final String displayName;
  final String? avatarUrl;
  final String role;
  final DateTime joinedAt;

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    return GroupMember(
      id: json['id'] as String,
      userId: json['userId'] as String,
      displayName: json['displayName'] as String,
      avatarUrl: json['avatarUrl'] as String?,
      role: json['role'] as String,
      joinedAt: DateTime.parse(json['joinedAt'] as String),
    );
  }
}

class GroupSummary {
  const GroupSummary({
    required this.id,
    required this.name,
    required this.avatarUrl,
    required this.status,
    required this.myRole,
  });

  final String id;
  final String name;
  final String? avatarUrl;
  final String status;
  final String myRole;

  factory GroupSummary.fromJson(Map<String, dynamic> json) {
    return GroupSummary(
      id: json['id'] as String,
      name: json['name'] as String,
      avatarUrl: json['avatarUrl'] as String?,
      status: json['status'] as String,
      myRole: json['myRole'] as String,
    );
  }
}

class GroupDetail {
  const GroupDetail({
    required this.id,
    required this.name,
    required this.avatarUrl,
    required this.status,
    required this.myRole,
    required this.members,
  });

  final String id;
  final String name;
  final String? avatarUrl;
  final String status;
  final String myRole;
  final List<GroupMember> members;

  bool get isOwner => myRole == 'OWNER';

  factory GroupDetail.fromJson(Map<String, dynamic> json) {
    return GroupDetail(
      id: json['id'] as String,
      name: json['name'] as String,
      avatarUrl: json['avatarUrl'] as String?,
      status: json['status'] as String,
      myRole: json['myRole'] as String,
      members: (json['members'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(GroupMember.fromJson)
          .toList(),
    );
  }
}

class GroupsService {
  GroupsService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<List<GroupSummary>> listMyGroups() async {
    final response = await _dio.get<Map<String, dynamic>>('/groups');
    final data = response.data!['data'];
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(GroupSummary.fromJson).toList();
  }

  Future<GroupDetail> getDetail(String groupId) async {
    final response = await _dio.get<Map<String, dynamic>>('/groups/$groupId');
    return GroupDetail.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
}

final groupsServiceProvider = Provider<GroupsService>((ref) {
  return GroupsService(dio: ref.watch(dioProvider));
});
