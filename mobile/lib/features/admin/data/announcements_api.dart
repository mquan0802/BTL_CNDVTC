import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

enum AnnouncementStatus {
  draft('DRAFT', 'Nháp'),
  scheduled('SCHEDULED', 'Đã hẹn'),
  sent('SENT', 'Đã gửi');

  const AnnouncementStatus(this.wire, this.label);

  final String wire;
  final String label;

  static AnnouncementStatus fromWire(String value) => values.firstWhere((s) => s.wire == value);
}

/// Thông báo hệ thống do admin soạn (spec 2026-11-12).
class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.body,
    required this.status,
    required this.sendAt,
    required this.sentAt,
    required this.pushedCount,
    required this.failedCount,
    required this.updatedAt,
  });

  factory Announcement.fromJson(Map<String, dynamic> json) => Announcement(
        id: json['id'] as String,
        title: json['title'] as String,
        body: json['body'] as String,
        status: AnnouncementStatus.fromWire(json['status'] as String),
        sendAt: _date(json['sendAt']),
        sentAt: _date(json['sentAt']),
        pushedCount: json['pushedCount'] as int?,
        failedCount: json['failedCount'] as int?,
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );

  final String id;
  final String title;
  final String body;
  final AnnouncementStatus status;
  final DateTime? sendAt;
  final DateTime? sentAt;

  /// Số tin FCM nhận để gửi đi, chụp một lần lúc gửi. `null` = đang gửi hoặc bị ngắt.
  final int? pushedCount;
  final int? failedCount;
  final DateTime updatedAt;

  static DateTime? _date(Object? value) => value == null ? null : DateTime.parse(value as String);
}

/// Dòng số liệu của một thông báo đã gửi (spec Mục 6.3, Mục 8).
String sentSummary(Announcement a, DateTime now) {
  final pushed = a.pushedCount;
  if (pushed != null) return 'Đẩy thành công $pushed · Lỗi ${a.failedCount ?? 0}';
  final sentAt = a.sentAt;
  if (sentAt != null && now.difference(sentAt) < const Duration(minutes: 10)) return 'Đang gửi…';
  return 'Không có số liệu (gửi bị ngắt)';
}

class AnnouncementsApi {
  AnnouncementsApi({required Dio dio}) : _dio = dio;

  final Dio _dio;
  static const _base = '/admin/announcements';

  Future<List<Announcement>> list(AnnouncementStatus status) async {
    final response = await _dio.get<Map<String, dynamic>>(_base, queryParameters: {'status': status.wire});
    final data = response.data?['data'] as List<dynamic>? ?? const [];
    return [for (final e in data) Announcement.fromJson(e as Map<String, dynamic>)];
  }

  Future<Announcement> create({required String title, required String body}) =>
      _one(_dio.post<Map<String, dynamic>>(_base, data: {'title': title, 'body': body}));

  Future<Announcement> update(String id, {required String title, required String body}) =>
      _one(_dio.patch<Map<String, dynamic>>('$_base/$id', data: {'title': title, 'body': body}));

  Future<void> delete(String id) async {
    await _dio.delete<void>('$_base/$id');
  }

  Future<Announcement> schedule(String id, DateTime sendAt) => _one(
        _dio.post<Map<String, dynamic>>('$_base/$id/schedule', data: {'sendAt': sendAt.toUtc().toIso8601String()}),
      );

  Future<Announcement> unschedule(String id) => _one(_dio.post<Map<String, dynamic>>('$_base/$id/unschedule'));

  Future<Announcement> send(String id) => _one(_dio.post<Map<String, dynamic>>('$_base/$id/send'));

  Future<Announcement> _one(Future<Response<Map<String, dynamic>>> request) async {
    final response = await request;
    return Announcement.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
}

final announcementsApiProvider = Provider<AnnouncementsApi>((ref) {
  return AnnouncementsApi(dio: ref.watch(dioProvider));
});
