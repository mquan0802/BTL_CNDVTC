import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';

import '../../logging/app_logger.dart';
import '../../network/api_exception.dart';
import '../queue/outbox_store.dart';
import '../storage/local_store.dart';
import 'conflict_rules.dart';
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
/// 426 (app quá cũ) cũng tạm thời: giữ thao tác để bản app mới gửi lại sau khi cập nhật.
({SendFailure kind, int status, String code, String message}) classifySendError(Object error) {
  final api = error is DioException && error.error is ApiException ? error.error! as ApiException : null;
  if (api == null) return (kind: SendFailure.retryLater, status: 0, code: 'UNKNOWN', message: '$error');
  final s = api.statusCode;
  final kind = api.isNetworkError
      ? SendFailure.offline
      : (s >= 500 || s == 429 || s == 426 || s == 401 || s < 400)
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
      'approvals': d['approvals'],
      'version': d['version'],
      'splitType': d['splitType'],
      'receiptUrl': d['receiptUrl'],
      'updatedAt': d['updatedAt'],
      'revision': 0,
    };

/// Số lần một thao tác được rebase rồi gửi lại trong một lượt (spec G3-8, Mục 5.1) — chặn vòng lặp vô hạn
/// khi có thay đổi chen vào giữa lúc lấy bản máy chủ và lúc gửi lại.
const maxResendsPerFlush = 3;

/// Một thao tác lỗi tạm thời (5xx…) liên tiếp từng này lần thì các lượt sau chỉ thử nó một lần rồi bỏ qua,
/// gửi tiếp các thao tác phía sau — một khoản chi hỏng không được chặn cả hàng đợi.
const maxConsecutiveTransientFailures = 5;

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

  // ponytail: đếm trong bộ nhớ, tắt app là đếm lại từ 0; lưu vào OutboxOp nếu cần bền qua lần mở app.
  final _transientFailures = <String, int>{};

  /// Thao tác bỏ qua trong lượt đang chạy (đã lỗi tạm thời quá [maxConsecutiveTransientFailures] lần).
  final _skipThisPass = <String>{};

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
    _skipThisPass.clear();
    try {
      for (;;) {
        final op = await _outbox.beginSend(owner, skip: _skipThisPass);
        if (op == null) return;
        final stop = op.op == OutboxOp.createExpense
            ? await _sendCreate(op, sentGroups)
            : await _sendChange(op, sentGroups);
        if (stop) return;
      }
    } finally {
      sentGroups.forEach(_onGroupSent);
    }
  }

  /// Trả true = dừng cả lượt (mất mạng / lỗi tạm thời).
  Future<bool> _sendCreate(OutboxOp op, Set<String> sentGroups) async {
    try {
      final data = await _api.createExpense(op.groupId, op.body, idempotencyKey: op.localId);
      await _store.putAll(Boxes.expenses, {
        Boxes.itemKey(op.groupId, data['id'] as String): expenseChangeFromResponse(data),
      });
      await _outbox.completeSend(op.localId);
      _sent(op, sentGroups);
      return false;
    } on Object catch (e) {
      final failure = classifySendError(e);
      if (failure.kind != SendFailure.rejected) return _pause(op, failure.kind, failure.code);
      AppLogger.warning('Máy chủ từ chối thao tác ${op.localId}: ${failure.code}', context: 'Outbox');
      await _outbox.markDead(op.localId, status: failure.status, code: failure.code, message: failure.message);
      return false;
    }
  }

  /// Sửa/xóa khoản chi đã đồng bộ, kèm vòng phân xử Mục 7.14 (spec G3-8, Mục 5.1).
  Future<bool> _sendChange(OutboxOp first, Set<String> sentGroups) async {
    var op = first;
    for (var round = 0; round <= maxResendsPerFlush; round++) {
      try {
        if (op.discard != null) {
          await _api.discardOfflineChange(
            op.targetId!,
            {
              'op': op.op == OutboxOp.deleteExpense ? 'DELETE' : 'UPDATE',
              'reason': op.discard,
              'clientTimestamp': op.clientTimestamp!.toUtc().toIso8601String(),
              'changes': op.body,
            },
            idempotencyKey: op.localId,
          );
          await _outbox.completeSend(op.localId);
          return false;
        }
        final key = Boxes.itemKey(op.groupId, op.targetId!);
        if (op.op == OutboxOp.deleteExpense) {
          await _api.deleteExpense(op.targetId!, idempotencyKey: op.localId);
          await _store.deleteAll(Boxes.expenses, [key]);
        } else {
          final data = await _api.updateExpense(
            op.targetId!,
            {...op.body, 'version': op.base!['version']},
            idempotencyKey: op.localId,
          );
          await _store.putAll(Boxes.expenses, {key: expenseChangeFromResponse(data)});
        }
        await _outbox.completeSend(op.localId);
        _sent(op, sentGroups);
        return false;
      } on Object catch (e) {
        final failure = classifySendError(e);
        if (failure.kind != SendFailure.rejected) return _pause(op, failure.kind, failure.code);
        if (op.discard != null) {
          // Máy chủ từ chối hẳn việc ghi nhật ký (thường là mất quyền): không thể ghi được nữa, bỏ để không kẹt mãi.
          AppLogger.warning('Không ghi được nhật ký bỏ thao tác ${op.localId}: ${failure.code}', context: 'Outbox');
          await _outbox.completeSend(op.localId);
          return false;
        }
        if (failure.status == 403 || failure.status == 404) {
          await _outbox.markConflict(op.localId,
              reason: failure.code, status: failure.status, message: failure.message, server: null);
          return false;
        }
        final Map<String, dynamic> server;
        try {
          server = expenseChangeFromResponse(await _api.getExpense(op.targetId!));
        } on Object catch (e2) {
          final f2 = classifySendError(e2);
          if (f2.kind != SendFailure.rejected) return _pause(op, f2.kind, f2.code);
          await _outbox.markConflict(op.localId,
              reason: failure.code, status: failure.status, message: failure.message, server: null);
          return false;
        }
        switch (decideAfterReject(op: op, code: failure.code, server: server)) {
          case ResendOnServer():
            final next =
                await _outbox.rebase(op.localId, server: server, preview: rebasePreview(server, op.preview, op.body));
            if (next == null) return false;
            op = next;
          case DiscardOp(:final reason):
            final next = await _outbox.markDiscard(op.localId, reason);
            if (next == null) return false;
            op = next;
          case ConflictOp(:final reason):
            await _outbox.markConflict(op.localId,
                reason: reason, status: failure.status, message: failure.message, server: server);
            return false;
        }
      }
    }
    return _pause(op, SendFailure.retryLater, 'TOO_MANY_RESENDS');
  }

  void _sent(OutboxOp op, Set<String> sentGroups) {
    sentGroups.add(op.groupId);
    _transientFailures.remove(op.localId);
    _retryStep = 0;
    cancelRetry();
  }

  Future<bool> _pause(OutboxOp op, SendFailure kind, String code) async {
    await _outbox.abortSend(op.localId);
    if (kind == SendFailure.retryLater) {
      AppLogger.warning('Gửi thao tác ${op.localId} lỗi tạm thời: $code', context: 'Outbox');
      _scheduleRetry();
      final failures = _transientFailures[op.localId] = (_transientFailures[op.localId] ?? 0) + 1;
      if (failures >= maxConsecutiveTransientFailures) {
        _skipThisPass.add(op.localId);
        return false;
      }
    }
    return true;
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
