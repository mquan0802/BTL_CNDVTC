import 'package:group_expense/features/admin/data/announcements_api.dart';

Announcement announcement(
  String id, {
  AnnouncementStatus status = AnnouncementStatus.draft,
  String title = 'Bảo trì',
  String body = 'Tối nay 2h sáng',
  DateTime? sendAt,
  DateTime? sentAt,
  int? pushed,
  int? failed,
}) =>
    Announcement(
      id: id,
      title: title,
      body: body,
      status: status,
      sendAt: sendAt,
      sentAt: sentAt,
      pushedCount: pushed,
      failedCount: failed,
      updatedAt: DateTime(2026, 11, 12, 9),
    );

/// API giả: danh sách theo trạng thái cấu hình sẵn; ghi lại mọi lệnh ghi để kiểm.
class FakeAnnouncementsApi implements AnnouncementsApi {
  Map<AnnouncementStatus, List<Announcement>> byStatus = {for (final s in AnnouncementStatus.values) s: []};

  /// Khác null thì MỌI lệnh ghi ném lỗi này.
  Object? failWith;

  final calls = <String>[];
  DateTime? scheduledAt;

  void _maybeFail() {
    final error = failWith;
    if (error != null) throw error;
  }

  @override
  Future<List<Announcement>> list(AnnouncementStatus status) async => byStatus[status]!;

  @override
  Future<Announcement> create({required String title, required String body}) async {
    _maybeFail();
    calls.add('create $title|$body');
    return announcement('new', title: title, body: body);
  }

  @override
  Future<Announcement> update(String id, {required String title, required String body}) async {
    _maybeFail();
    calls.add('update $id $title|$body');
    return announcement(id, title: title, body: body);
  }

  @override
  Future<void> delete(String id) async {
    _maybeFail();
    calls.add('delete $id');
  }

  @override
  Future<Announcement> schedule(String id, DateTime sendAt) async {
    _maybeFail();
    calls.add('schedule $id');
    scheduledAt = sendAt;
    return announcement(id, status: AnnouncementStatus.scheduled, sendAt: sendAt);
  }

  @override
  Future<Announcement> unschedule(String id) async {
    _maybeFail();
    calls.add('unschedule $id');
    return announcement(id);
  }

  @override
  Future<Announcement> send(String id) async {
    _maybeFail();
    calls.add('send $id');
    return announcement(id, status: AnnouncementStatus.sent, sentAt: DateTime.now());
  }
}
