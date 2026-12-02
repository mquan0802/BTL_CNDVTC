import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/network/api_exception.dart';
import '../data/announcements_api.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Soạn / sửa / xem một thông báo hệ thống (spec 2026-11-12 Mục 8). Pop `true` khi có thay đổi.
class AnnouncementComposeScreen extends ConsumerStatefulWidget {
  const AnnouncementComposeScreen({super.key, this.announcement});

  final Announcement? announcement;

  @override
  ConsumerState<AnnouncementComposeScreen> createState() => _AnnouncementComposeScreenState();
}

class _AnnouncementComposeScreenState extends ConsumerState<AnnouncementComposeScreen> {
  late final _title = TextEditingController(text: widget.announcement?.title);
  late final _body = TextEditingController(text: widget.announcement?.body);
  late String? _id = widget.announcement?.id;
  bool _busy = false;

  AnnouncementStatus? get _status => widget.announcement?.status;
  bool get _readOnly => _status == AnnouncementStatus.sent;
  bool get _canAct => !_busy && _title.text.trim().isNotEmpty && _body.text.trim().isNotEmpty;
  AnnouncementsApi get _api => ref.read(announcementsApiProvider);

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  /// Lưu nội dung đang soạn; trả id. Chưa có id thì tạo nháp, có rồi thì sửa.
  Future<String> _save() async {
    final title = _title.text.trim();
    final body = _body.text.trim();
    final id = _id;
    if (id == null) {
      final created = await _api.create(title: title, body: body);
      _id = created.id;
      return created.id;
    }
    await _api.update(id, title: title, body: body);
    return id;
  }

  /// Chạy một thao tác: khoá nút từ cú bấm đầu, thành công thì đóng màn.
  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger.showSnackBarNow(SnackBar(content: Text(done)));
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      messenger.showSnackBarNow(SnackBar(content: Text(userMessage(error))));
      if (!mounted) return;
      // 409: trạng thái đã đổi ở nơi khác (vd. cron vừa gửi) — về danh sách để thấy trạng thái thật.
      if (_isConflict(error)) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _busy = false);
      }
    }
  }

  static bool _isConflict(Object error) =>
      error is DioException && error.error is ApiException && (error.error! as ApiException).statusCode == 409;

  Future<bool> _confirm(String title, String content, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(action)),
        ],
      ),
    );
    return ok == true;
  }

  Future<DateTime?> _pickDateTime() async {
    final now = DateTime.now();
    final current = widget.announcement?.sendAt?.toLocal();
    final initial = current != null && current.isAfter(now) ? current : now.add(const Duration(hours: 1));
    final day = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (day == null || !mounted) return null;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null) return null;
    return DateTime(day.year, day.month, day.day, time.hour, time.minute);
  }

  /// Thông báo đã hẹn giờ: lưu chỉ sửa nội dung, KHÔNG gỡ lịch — nhãn phải nói rõ, nếu không admin tưởng đã về nháp.
  bool get _keepsSchedule => _status == AnnouncementStatus.scheduled;

  Future<void> _saveDraft() =>
      _run(() async => _save(), _keepsSchedule ? 'Đã lưu thay đổi (vẫn hẹn gửi)' : 'Đã lưu nháp');

  Future<void> _schedule() async {
    final at = await _pickDateTime();
    if (at == null || !mounted) return;
    if (!at.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBarNow(
        const SnackBar(content: Text('Giờ hẹn phải ở tương lai — muốn gửi luôn thì bấm "Gửi ngay"')),
      );
      return;
    }
    await _run(() async => _api.schedule(await _save(), at), 'Đã hẹn gửi lúc ${formatDateTimeForDisplay(at)}');
  }

  Future<void> _sendNow() async {
    final ok = await _confirm(
      'Gửi tới tất cả người dùng?',
      'Thông báo sẽ vào hộp thư của mọi người và được đẩy lên máy. Không thu hồi được.',
      'Gửi',
    );
    if (!ok) return;
    await _run(() async => _api.send(await _save()), 'Đang gửi thông báo tới người dùng');
  }

  Future<void> _unschedule() => _run(() => _api.unschedule(_id!), 'Đã bỏ hẹn — thông báo về Nháp');

  Future<void> _delete() async {
    if (!await _confirm('Xoá bản nháp?', 'Không khôi phục được.', 'Xoá')) return;
    await _run(() => _api.delete(_id!), 'Đã xoá nháp');
  }

  static final _tall = OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48));

  @override
  Widget build(BuildContext context) {
    final a = widget.announcement;
    final sendAt = a?.sendAt;
    return Scaffold(
      appBar: AppBar(
        title: Text(a == null ? 'Soạn thông báo' : _readOnly ? 'Thông báo đã gửi' : 'Sửa thông báo'),
        actions: [
          if (_status == AnnouncementStatus.draft)
            IconButton(
              tooltip: 'Xoá nháp',
              icon: const Icon(Icons.delete_outline),
              onPressed: _busy ? null : _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_status == AnnouncementStatus.scheduled && sendAt != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.schedule),
                title: Text('Đang hẹn gửi lúc ${formatDateTimeForDisplay(sendAt.toLocal())}'),
                trailing: TextButton(onPressed: _busy ? null : _unschedule, child: const Text('Bỏ hẹn')),
              ),
            ),
          if (_readOnly && a != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.send_outlined),
                title: Text('Đã gửi lúc ${formatDateTimeForDisplay(a.sentAt!.toLocal())}'),
                subtitle: Text(sentSummary(a, DateTime.now())),
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            readOnly: _readOnly,
            decoration: const InputDecoration(labelText: 'Tiêu đề'),
            maxLength: 200,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _body,
            readOnly: _readOnly,
            decoration: const InputDecoration(labelText: 'Nội dung', alignLabelWithHint: true),
            maxLength: 2000,
            minLines: 4,
            maxLines: 10,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      bottomNavigationBar: _readOnly
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                // Hai hàng: 3 nút chung một hàng thì mỗi nút quá hẹp, chữ bị bẻ dòng.
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(child: OutlinedButton(onPressed: _canAct ? _saveDraft : null, style: _tall, child: Text(_keepsSchedule ? 'Lưu thay đổi (vẫn hẹn gửi)' : 'Lưu nháp', textAlign: TextAlign.center))),
                        const SizedBox(width: 8),
                        Expanded(child: OutlinedButton(onPressed: _canAct ? _schedule : null, style: _tall, child: const Text('Hẹn giờ…'))),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FilledButton(onPressed: _canAct ? _sendNow : null, child: const Text('Gửi ngay')),
                  ],
                ),
              ),
            ),
    );
  }
}
