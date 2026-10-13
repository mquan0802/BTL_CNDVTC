import 'dart:async';
import 'dart:math';

import '../storage/local_store.dart';

/// Một thao tác trong hàng đợi (spec G3-7, Mục 4.1). `localId` sinh lúc xếp hàng và
/// đồng thời là `Idempotency-Key` (QT-23) — bộ gửi không bao giờ sinh khóa mới.
class OutboxOp {
  const OutboxOp({
    required this.localId,
    required this.op,
    required this.groupId,
    required this.ownerUserId,
    required this.createdAt,
    required this.body,
    required this.preview,
    this.errorStatus,
    this.errorCode,
    this.errorMessage,
    this.deadAt,
  });

  static const createExpense = 'CREATE_EXPENSE';

  final String localId;
  final String op;
  final String groupId;
  final String ownerUserId;
  final DateTime createdAt;

  /// Đúng request body gửi lên máy chủ.
  final Map<String, dynamic> body;

  /// Dạng `ExpenseChange` (id = localId) để hiện trong danh sách và tính số dư tạm.
  final Map<String, dynamic> preview;

  final int? errorStatus;
  final String? errorCode;
  final String? errorMessage;
  final DateTime? deadAt;

  bool get isDead => deadAt != null;

  OutboxOp _alive({Map<String, dynamic>? body, Map<String, dynamic>? preview}) => OutboxOp(
        localId: localId,
        op: op,
        groupId: groupId,
        ownerUserId: ownerUserId,
        createdAt: createdAt,
        body: body ?? this.body,
        preview: preview ?? this.preview,
      );

  OutboxOp _dead({required int status, required String code, required String message, required DateTime at}) =>
      OutboxOp(
        localId: localId,
        op: op,
        groupId: groupId,
        ownerUserId: ownerUserId,
        createdAt: createdAt,
        body: body,
        preview: preview,
        errorStatus: status,
        errorCode: code,
        errorMessage: message,
        deadAt: at,
      );

  Map<String, dynamic> toJson() => {
        'localId': localId,
        'op': op,
        'groupId': groupId,
        'ownerUserId': ownerUserId,
        'createdAt': createdAt.toIso8601String(),
        'body': body,
        'preview': preview,
        'errorStatus': errorStatus,
        'errorCode': errorCode,
        'errorMessage': errorMessage,
        'deadAt': deadAt?.toIso8601String(),
      };

  factory OutboxOp.fromJson(Map<String, dynamic> json) => OutboxOp(
        localId: json['localId'] as String,
        op: json['op'] as String,
        groupId: json['groupId'] as String,
        ownerUserId: json['ownerUserId'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        body: json['body'] as Map<String, dynamic>,
        preview: json['preview'] as Map<String, dynamic>,
        errorStatus: json['errorStatus'] as int?,
        errorCode: json['errorCode'] as String?,
        errorMessage: json['errorMessage'] as String?,
        deadAt: json['deadAt'] == null ? null : DateTime.parse(json['deadAt'] as String),
      );
}

int _byCreation(OutboxOp a, OutboxOp b) {
  final byTime = a.createdAt.compareTo(b.createdAt);
  return byTime != 0 ? byTime : a.localId.compareTo(b.localId);
}

/// Sửa / xóa một thao tác đang được gửi hoặc vừa gửi xong (spec Mục 4.2).
class OutboxEditRejected implements Exception {
  const OutboxEditRejected();

  String get message => 'Khoản chi vừa được gửi lên máy chủ. Cần có mạng để sửa.';

  @override
  String toString() => message;
}

/// Hàng đợi trên đĩa (`outbox`) và hàng đợi chết (`outbox_dead`). Mọi thao tác đọc-ghi
/// chạy nối tiếp qua một khóa: chặn ca người dùng lưu bản sửa đúng lúc bộ gửi đang gửi bản cũ.
class OutboxStore {
  OutboxStore(this._store, {Random? random, DateTime Function()? clock})
      : _random = random ?? Random.secure(),
        _clock = clock ?? DateTime.now;

  final LocalStore _store;
  final Random _random;
  final DateTime Function() _clock;

  /// "Đang gửi" chỉ giữ trong bộ nhớ: app tắt giữa lúc gửi thì lần sau gửi lại cùng khóa.
  final _sending = <String>{};
  final _sendingChanges = StreamController<void>.broadcast();

  // Tạo lười ở lần dùng đầu tiên, không phải lúc khởi tạo: một `Future` dựng sẵn mang theo
  // zone của nơi khởi tạo nó. Nếu `OutboxStore` được dựng trong `setUp()` của widget test
  // (trước khi `testWidgets` mở zone FakeAsync riêng), `Future.value()` dựng ngay lúc đó sẽ
  // kẹt trong zone cũ và không bao giờ được `pumpAndSettle` của zone mới xử lý tới — treo mãi.
  Future<void>? _tail;

  Future<T> _locked<T>(Future<T> Function() action) {
    final result = (_tail ?? Future.value()).then((_) => action());
    _tail = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  String _newLocalId() =>
      [for (var i = 0; i < 16; i++) _random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();

  Map<String, dynamic> _normalize(Map<String, dynamic> preview, String localId, String ownerUserId) =>
      {...preview, 'id': localId, 'createdByUserId': ownerUserId, 'status': 'ACTIVE'};

  bool isSending(String localId) => _sending.contains(localId);

  Stream<void> watch() =>
      mergeChanges([_store.watch(const [Boxes.outbox, Boxes.outboxDead]), _sendingChanges.stream]);

  Future<List<OutboxOp>> _read(String box, String ownerUserId, String? groupId) async =>
      (await _store.getByPrefix(box, ''))
          .map(OutboxOp.fromJson)
          .where((o) => o.ownerUserId == ownerUserId && (groupId == null || o.groupId == groupId))
          .toList()
        ..sort(_byCreation);

  Future<List<OutboxOp>> pending(String ownerUserId, {String? groupId}) => _read(Boxes.outbox, ownerUserId, groupId);

  /// Mục có ở cả hai box (app tắt giữa hai lần ghi) được coi là đang chờ.
  Future<List<OutboxOp>> dead(String ownerUserId, {String? groupId}) async {
    final waiting = {for (final o in await pending(ownerUserId, groupId: groupId)) o.localId};
    return (await _read(Boxes.outboxDead, ownerUserId, groupId)).where((o) => !waiting.contains(o.localId)).toList();
  }

  Future<OutboxOp?> find(String localId) async {
    final json = await _store.get(Boxes.outbox, localId) ?? await _store.get(Boxes.outboxDead, localId);
    return json == null ? null : OutboxOp.fromJson(json);
  }

  Future<String> enqueueCreate({
    required String groupId,
    required String ownerUserId,
    required Map<String, dynamic> body,
    required Map<String, dynamic> preview,
  }) =>
      _locked(() async {
        final localId = _newLocalId();
        final op = OutboxOp(
          localId: localId,
          op: OutboxOp.createExpense,
          groupId: groupId,
          ownerUserId: ownerUserId,
          createdAt: _clock().toUtc(),
          body: body,
          preview: _normalize(preview, localId, ownerUserId),
        );
        await _store.putAll(Boxes.outbox, {localId: op.toJson()});
        return localId;
      });

  Future<void> updatePending(String localId, {required Map<String, dynamic> body, required Map<String, dynamic> preview}) =>
      _locked(() async {
        final json = await _store.get(Boxes.outbox, localId);
        if (json == null || _sending.contains(localId)) throw const OutboxEditRejected();
        final op = OutboxOp.fromJson(json);
        await _store.putAll(Boxes.outbox, {
          localId: op._alive(body: body, preview: _normalize(preview, localId, op.ownerUserId)).toJson(),
        });
      });

  Future<void> remove(String localId) => _locked(() async {
        if (_sending.contains(localId)) throw const OutboxEditRejected();
        await _store.deleteAll(Boxes.outbox, [localId]);
        await _store.deleteAll(Boxes.outboxDead, [localId]);
      });

  /// Đưa mục chết về hàng chờ, giữ `localId` — máy chủ chưa ghi gì nên dùng lại khóa vẫn an toàn.
  /// Ghi vào `outbox` trước rồi mới xóa khỏi `outbox_dead`: tắt app giữa chừng thì mục vẫn còn.
  Future<void> revive(String localId, {Map<String, dynamic>? body, Map<String, dynamic>? preview}) =>
      _locked(() async {
        final json = await _store.get(Boxes.outboxDead, localId);
        if (json == null) return;
        final op = OutboxOp.fromJson(json);
        final alive = op._alive(
          body: body,
          preview: preview == null ? null : _normalize(preview, localId, op.ownerUserId),
        );
        await _store.putAll(Boxes.outbox, {localId: alive.toJson()});
        await _store.deleteAll(Boxes.outboxDead, [localId]);
      });

  /// Thao tác kế tiếp để gửi, đã đánh dấu "đang gửi" TRƯỚC khi trả về (spec Mục 4.2).
  Future<OutboxOp?> beginSend(String ownerUserId) => _locked(() async {
        for (final op in await pending(ownerUserId)) {
          if (_sending.add(op.localId)) {
            _sendingChanges.add(null);
            return op;
          }
        }
        return null;
      });

  Future<void> completeSend(String localId) => _locked(() async {
        await _store.deleteAll(Boxes.outbox, [localId]);
        await _store.deleteAll(Boxes.outboxDead, [localId]);
        _release(localId);
      });

  Future<void> abortSend(String localId) => _locked(() async => _release(localId));

  Future<void> markDead(String localId, {required int status, required String code, required String message}) =>
      _locked(() async {
        final json = await _store.get(Boxes.outbox, localId);
        if (json != null) {
          final dead = OutboxOp.fromJson(json)._dead(status: status, code: code, message: message, at: _clock().toUtc());
          await _store.putAll(Boxes.outboxDead, {localId: dead.toJson()});
          await _store.deleteAll(Boxes.outbox, [localId]);
        }
        _release(localId);
      });

  void _release(String localId) {
    if (_sending.remove(localId)) _sendingChanges.add(null);
  }
}
