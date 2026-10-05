import '../../groups/data/groups_service.dart';

/// Member id của người dùng trong nhóm, null nếu chưa tải hồ sơ hoặc không phải thành viên.
String? myMemberIdOf(GroupDetail group, String? userId) {
  if (userId == null) return null;
  for (final m in group.members) {
    if (m.userId == userId) return m.id;
  }
  return null;
}
