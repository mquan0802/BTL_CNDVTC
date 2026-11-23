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

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'displayName': displayName,
        'avatarUrl': avatarUrl,
        'role': role,
        'joinedAt': joinedAt.toIso8601String(),
      };
}

/// Nhãn cá nhân gắn vào nhóm — chỉ người tạo thấy. `color` dạng '#RRGGBB' hoặc null (bỏ qua `icon` của máy chủ).
class GroupLabel {
  const GroupLabel({required this.id, required this.title, this.color});

  final String id;
  final String title;
  final String? color;

  factory GroupLabel.fromJson(Map<String, dynamic> json) =>
      GroupLabel(id: json['id'] as String, title: json['title'] as String, color: json['color'] as String?);

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'color': color};
}

class GroupSummary {
  const GroupSummary({
    required this.id,
    required this.name,
    required this.avatarUrl,
    required this.status,
    required this.myRole,
    this.myBalance,
    this.labels = const [],
  });

  final String id;
  final String name;
  final String? avatarUrl;
  final String status;
  final String myRole;

  /// Nhóm đã lưu trữ — tab "Đã chốt sổ" ở danh sách nhóm.
  bool get isArchived => status == 'ARCHIVED';

  /// MoneyString có dấu: dương = nhóm đang nợ mình, âm = mình đang nợ nhóm, '0' = cân bằng.
  /// null = backend chưa trả trường này (VD server chưa chạy bản có myBalance) — không được coi là cân bằng.
  final String? myBalance;

  /// Nhãn cá nhân của mình trên nhóm này. Kho lưu từ bản cũ không có trường này → rỗng.
  final List<GroupLabel> labels;

  factory GroupSummary.fromJson(Map<String, dynamic> json) {
    return GroupSummary(
      id: json['id'] as String,
      name: json['name'] as String,
      avatarUrl: json['avatarUrl'] as String?,
      status: json['status'] as String,
      myRole: json['myRole'] as String,
      myBalance: json['myBalance'] as String?,
      labels: [
        for (final l in (json['labels'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>())
          GroupLabel.fromJson(l),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'avatarUrl': avatarUrl,
        'status': status,
        'myRole': myRole,
        'myBalance': myBalance,
        'labels': [for (final l in labels) l.toJson()],
      };
}

class GroupDetail {
  const GroupDetail({
    required this.id,
    required this.name,
    required this.avatarUrl,
    required this.status,
    required this.myRole,
    required this.joinApproval,
    required this.members,
    this.kind = 'GROUP',
  });

  final String id;
  final String name;
  final String? avatarUrl;
  final String status;
  final String myRole;
  final String joinApproval;
  final List<GroupMember> members;

  /// 'GROUP' = nhóm thường; 'HIDDEN' = sổ nợ riêng của tab "Sổ nợ" (ẩn mọi thao tác quản trị).
  final String kind;

  bool get isOwner => myRole == 'OWNER';
  bool get requiresJoinApproval => joinApproval != 'AUTO';
  bool get isHidden => kind == 'HIDDEN';

  GroupDetail copyWith({String? joinApproval}) {
    return GroupDetail(
      id: id,
      name: name,
      avatarUrl: avatarUrl,
      status: status,
      myRole: myRole,
      joinApproval: joinApproval ?? this.joinApproval,
      members: members,
      kind: kind,
    );
  }

  factory GroupDetail.fromJson(Map<String, dynamic> json) {
    return GroupDetail(
      id: json['id'] as String,
      name: json['name'] as String,
      avatarUrl: json['avatarUrl'] as String?,
      status: json['status'] as String,
      myRole: json['myRole'] as String,
      joinApproval: json['joinApproval'] as String,
      members: (json['members'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(GroupMember.fromJson)
          .toList(),
      // Bản lưu ngoại tuyến từ trước khi có trường này không có `kind` — coi là nhóm thường.
      kind: json['kind'] as String? ?? 'GROUP',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'avatarUrl': avatarUrl,
        'status': status,
        'myRole': myRole,
        'joinApproval': joinApproval,
        'members': [for (final m in members) m.toJson()],
        'kind': kind,
      };
}

class GroupsService {
  GroupsService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<GroupDetail> createGroup(String name) async {
    final response = await _dio.post<Map<String, dynamic>>('/groups', data: {'name': name});
    return GroupDetail.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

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

  /// Số dư (MoneyString) của [userId] trong nhóm — dương = được nhận, âm = đang nợ.
  Future<String> getMyBalance(String groupId, String userId) async {
    final response = await _dio.get<Map<String, dynamic>>('/groups/$groupId/balances');
    final balances = (response.data!['data'] as Map<String, dynamic>)['balances'] as List<dynamic>;
    for (final b in balances.whereType<Map<String, dynamic>>()) {
      final user = b['user'] as Map<String, dynamic>?;
      if (user?['userId'] == userId) return b['balance'] as String;
    }
    return '0';
  }

  /// Số dư của mọi thành viên: memberId → MoneyString có dấu. Dùng để đối chiếu với số tự tính ở máy.
  Future<Map<String, String>> getBalances(String groupId) async {
    final response = await _dio.get<Map<String, dynamic>>('/groups/$groupId/balances');
    final list = (response.data!['data'] as Map<String, dynamic>)['balances'] as List<dynamic>;
    return {
      for (final b in list.whereType<Map<String, dynamic>>()) b['memberId'] as String: b['balance'] as String,
    };
  }

  /// `joinApproval`: 'REQUIRED' = trưởng nhóm duyệt, 'AUTO' = tự động thêm.
  Future<String> updateSettings(String groupId, {required String joinApproval}) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/groups/$groupId/settings',
      data: {'joinApproval': joinApproval},
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    return data['joinApproval'] as String;
  }

  Future<void> addMember(String groupId, String userId) {
    return _dio.post<void>('/groups/$groupId/members', data: {'userId': userId});
  }

  /// Trưởng nhóm xoá thành viên (`memberId` là id thành viên trong nhóm, không phải userId).
  Future<void> removeMember(String groupId, String memberId) {
    return _dio.delete<void>('/groups/$groupId/members/$memberId');
  }

  Future<void> transferOwnership(String groupId, String toMemberId) {
    return _dio.post<void>('/groups/$groupId/transfer-ownership', data: {'toMemberId': toMemberId});
  }

  Future<void> leaveGroup(String groupId) {
    return _dio.post<void>('/groups/$groupId/leave');
  }

  // ─── Nhãn cá nhân ─────────────────────────────────────────────────────────

  Future<List<GroupLabel>> listLabels() async {
    final response = await _dio.get<Map<String, dynamic>>('/labels');
    final data = response.data!['data'];
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(GroupLabel.fromJson).toList();
  }

  Future<GroupLabel> createLabel(String title, {String? color}) async {
    final response = await _dio.post<Map<String, dynamic>>('/labels', data: {'title': title, 'color': color});
    return GroupLabel.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  /// Xóa nhãn khỏi tài khoản — máy chủ gỡ luôn khỏi mọi nhóm.
  Future<void> deleteLabel(String labelId) => _dio.delete<void>('/labels/$labelId');

  Future<void> addLabelToGroup(String groupId, String labelId) =>
      _dio.post<void>('/groups/$groupId/labels/$labelId');

  Future<void> removeLabelFromGroup(String groupId, String labelId) =>
      _dio.delete<void>('/groups/$groupId/labels/$labelId');
}

final groupsServiceProvider = Provider<GroupsService>((ref) {
  return GroupsService(dio: ref.watch(dioProvider));
});
