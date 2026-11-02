import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';

import '../../logging/app_logger.dart';
import '../../network/api_exception.dart';
import '../queue/outbox_store.dart';
import '../storage/local_store.dart';
import 'outbox_api.dart';

/// Chuỗi thời gian chờ khi máy chủ lỗi mà máy vẫn có mạng (spec Mục 5.2); giữ ở mức cuối.
const outboxRetryDelays = [
  Duration(seconds: 30),
  Duration(minutes: 1),
  Duration(minutes: 2),
  Duration(minutes: 5),
];

enum SendFailure { offline, retryLater, rejected }

/// Lỗi tạm thời giữ thao tác trong hàng đợi; 4xx nghiệp vụ đưa sang hàng đợi chết.
/// Lỗi không rõ nguồn gốc coi là tạm thời — không bao giờ bỏ khoản chi vì một lỗi lạ.
({SendFailure kind, int status, String code, String message}) classifySendError(Object error) {
  final api = error is DioException && error.error is ApiException ? error.error! as ApiException : null;
  if (api == null) return (kind: SendFailure.retryLater, status: 0, code: 'UNKNOWN', message: '$error');
  final s = api.statusCode;
  final kind = api.isNetworkError
      ? SendFailure.offline
      : (s >= 500 || s == 429 || s == 401 || s < 400)
          ? SendFailure.retryLater
          : SendFailure.rejected;
  return (kind: kind, status: s, code: api.errorCode, message: api.message);
}

/// Response tạo khoản chi → dạng `ExpenseChange` của kho G3-6. `revision` 0: lượt kéo sau ghi đè theo id.
Map<String, dynamic> expenseChangeFromResponse(Map<String, dynamic> d) => {
      'id': d['id'],
      'title': d['title'],
      'description': d['description'],
      'amount': d['amount'],
      'paidByMemberId': d['paidByMemberId'],
      'createdByUserId': d['createdByUserId'],
      'spentAt': d['spentAt'],
      'status': d['status'],
      'shares': d['shares'],
      'revision': 0,
    };

/// Gửi hàng đợi lên máy chủ (spec G3-7, Mục 5). Không bao giờ ném lỗi ra ngoài.
class OutboxSender {
  OutboxSender({
    required OutboxStore outbox,
    required LocalStore store,
    required OutboxApi api,
    required Future<String?> Function() currentUserId,
    bool Function()? serverReachable,
    void Function(String groupId)? onGroupSent,
    Timer Function(Duration, void Function())? startTimer,
  })  : _outbox = outbox,
        _store = store,
        _api = api,
        _currentUserId = currentUserId,
        _serverReachable = serverReachable ?? (() => true),
        _onGroupSent = onGroupSent ?? ((_) {}),
        _startTimer = startTimer ?? Timer.new;

  final OutboxStore _outbox;
  final LocalStore _store;
  final OutboxApi _api;
  final Future<String?> Function() _currentUserId;
  final bool Function() _serverReachable;
  final void Function(String groupId) _onGroupSent;
  final Timer Function(Duration, void Function()) _startTimer;

  Future<void>? _running;
  bool _again = false;
  int _retryStep = 0;
  Timer? _retryTimer;

  /// Một lượt một lúc. Gọi khi đang chạy thì nhận lại lượt đó, và lượt đó chạy thêm một vòng
  /// để không sót thao tác vừa xếp hàng.
  Future<void> flush() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _loop().whenComplete(() {
      _running = null;
    });
  }

  /// Dừng hẹn giờ thử lại khi app xuống nền; lần quay lại foreground sẽ gửi lại.
  void cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  Future<void> _loop() async {
    do {
      _again = false;
      await _flushOnce();
    } while (_again);
  }

  Future<void> _flushOnce() async {
    if (!_serverReachable()) return;
    final owner = await _currentUserId();
    if (owner == null) return;
    final sentGroups = <String>{};
    try {
      for (;;) {
        final op = await _outbox.beginSend(owner);
        if (op == null) return;
        try {
          final data = await _api.createExpense(op.groupId, op.body, idempotencyKey: op.localId);
          await _store.putAll(Boxes.expenses, {
            Boxes.itemKey(op.groupId, data['id'] as String): expenseChangeFromResponse(data),
          });
          await _outbox.completeSend(op.localId);
          sentGroups.add(op.groupId);
          _retryStep = 0;
          cancelRetry();
        } on Object catch (e) {
          final failure = classifySendError(e);
          switch (failure.kind) {
            case SendFailure.rejected:
              AppLogger.warning('Máy chủ từ chối thao tác ${op.localId}: ${failure.code}', context: 'Outbox');
              await _outbox.markDead(op.localId, status: failure.status, code: failure.code, message: failure.message);
            case SendFailure.offline:
              await _outbox.abortSend(op.localId);
              return;
            case SendFailure.retryLater:
              AppLogger.warning('Gửi thao tác ${op.localId} lỗi tạm thời: ${failure.code}', context: 'Outbox');
              await _outbox.abortSend(op.localId);
              _scheduleRetry();
              return;
          }
        }
      }
    } finally {
      sentGroups.forEach(_onGroupSent);
    }
  }

  void _scheduleRetry() {
    cancelRetry();
    final delay = outboxRetryDelays[min(_retryStep, outboxRetryDelays.length - 1)];
    _retryStep++;
    _retryTimer = _startTimer(delay, () {
      _retryTimer = null;
      flush();
    });
  }
}
