import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/admin/data/announcements_api.dart';

Map<String, dynamic> _json({
  String status = 'DRAFT',
  String? sendAt,
  String? sentAt,
  int? pushed,
  int? failed,
}) =>
    {
      'id': 'a1',
      'title': 'Bảo trì',
      'body': 'Tối nay 2h',
      'status': status,
      'sendAt': sendAt,
      'sentAt': sentAt,
      'pushedCount': pushed,
      'failedCount': failed,
      'createdAt': '2026-11-12T01:00:00.000Z',
      'updatedAt': '2026-11-12T01:00:00.000Z',
    };

/// Dio giả: ghi lại request, trả [data] đã bọc `{ data: ... }` như backend thật.
Dio _dio(List<RequestOptions> sent, Object? data) {
  return Dio(BaseOptions(baseUrl: 'http://test'))
    ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      sent.add(o);
      h.resolve(Response(requestOptions: o, statusCode: 200, data: {'data': data}));
    }));
}

void main() {
  group('AnnouncementsApi', () {
    test('list gửi status và đọc mảng', () async {
      final sent = <RequestOptions>[];
      final api = AnnouncementsApi(dio: _dio(sent, [_json()]));

      final items = await api.list(AnnouncementStatus.scheduled);

      expect(sent.single.path, '/admin/announcements');
      expect(sent.single.queryParameters, {'status': 'SCHEDULED'});
      expect(items.single.title, 'Bảo trì');
      expect(items.single.status, AnnouncementStatus.draft);
    });

    test('create / update / schedule / unschedule / send / delete gọi đúng đường dẫn', () async {
      final sent = <RequestOptions>[];
      final api = AnnouncementsApi(dio: _dio(sent, _json()));
      final at = DateTime.utc(2026, 11, 13, 2);

      await api.create(title: 'T', body: 'B');
      await api.update('a1', title: 'T2', body: 'B2');
      await api.schedule('a1', at);
      await api.unschedule('a1');
      await api.send('a1');
      await api.delete('a1');

      expect([for (final o in sent) '${o.method} ${o.path}'], [
        'POST /admin/announcements',
        'PATCH /admin/announcements/a1',
        'POST /admin/announcements/a1/schedule',
        'POST /admin/announcements/a1/unschedule',
        'POST /admin/announcements/a1/send',
        'DELETE /admin/announcements/a1',
      ]);
      expect(sent[0].data, {'title': 'T', 'body': 'B'});
      expect(sent[1].data, {'title': 'T2', 'body': 'B2'});
      expect(sent[2].data, {'sendAt': '2026-11-13T02:00:00.000Z'});
    });
  });

  group('sentSummary', () {
    final now = DateTime.utc(2026, 11, 12, 10);

    test('có số đếm → thành công và lỗi', () {
      final a = Announcement.fromJson(_json(status: 'SENT', sentAt: '2026-11-12T09:00:00.000Z', pushed: 980, failed: 12));
      expect(sentSummary(a, now), 'Đẩy thành công 980 · Lỗi 12');
    });

    test('chưa có số, gửi chưa quá 10 phút → đang gửi', () {
      final a = Announcement.fromJson(_json(status: 'SENT', sentAt: '2026-11-12T09:55:00.000Z'));
      expect(sentSummary(a, now), 'Đang gửi…');
    });

    test('chưa có số, quá 10 phút → gửi bị ngắt', () {
      final a = Announcement.fromJson(_json(status: 'SENT', sentAt: '2026-11-12T09:00:00.000Z'));
      expect(sentSummary(a, now), 'Không có số liệu (gửi bị ngắt)');
    });
  });
}
