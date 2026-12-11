import 'dart:async';
import 'dart:math';

import '../storage/local_store.dart';

/// Lý do bỏ một thao tác sửa/xóa — gửi kèm khi ghi nhật ký (spec G3-8, Mục 3.3).
abstract final class DiscardReason {
  static const superseded = 'SUPERSEDED';
  static const deletedOnServer = 'DELETED_ON_SERVER';
  static const userKeptServer = 'USER_KEPT_SERVER';
}

/// Máy chủ từ chối một thao tác sửa/xóa mà không quy tắc nào tự quyết được (spec G3-8, Mục 4.1).
class OutboxConflict {
  const OutboxConflict({
    required this.reason,
    required this.status,
    required this.message,
    required this.server,
    required this.at,
  });

  /// Mã lỗi máy chủ (`EXPENSE_LOCKED`, `INVALID_SPLIT`, …).
  final String reason;
  final int status;
  final String message;

  /// Ảnh chụp `ExpenseChange` của máy chủ lúc phát hiện; null khi mất quyền xem (403/404).
  final Map<String, dynamic>? server;
  final DateTime at;

  Map<String, dynamic> toJson() =>
      {'reason': reason, 'status': status, 'message': message, 'server': server, 'at': at.toIso8601String()};

  factory OutboxConflict.fromJson(Map<String, dynamic> json) => OutboxConflict(
        reason: json['reason'] as String,
        status: json['status'] as int,
        message: json['message'] as String,
        server: json['server'] as Map<String, dynamic>?,
        at: DateTime.parse(json['at'] as String),
      );
}

/// Một thao tác trong hàng đợi (spec G3-7, Mục 4.1; G3-8, Mục 4.1). `localId` sinh lúc xếp hàng và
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
    this.targetId,
    this.base,
    this.clientTimestamp,
    this.attempted = false,
    this.conflict,
    this.discard,
  });

  static const createExpense = 'CREATE_EXPENSE';
  static const updateExpense = 'UPDATE_EXPENSE';
  static const deleteExpense = 'DELETE_EXPENSE';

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

  /// Id khoản chi trên máy chủ — chỉ có ở UPDATE/DELETE.
  final String? targetId;

  /// Ảnh chụp `ExpenseChange` làm gốc khi tính phần đổi và gửi `version`.
  final Map<String, dynamic>? base;

  /// Giờ máy + độ lệch lúc lưu thay đổi gần nhất — cho quy tắc "bên sửa sau thắng".
  final DateTime? clientTimestamp;

  /// Đã từng gửi request đi (ghi xuống đĩa TRƯỚC khi gửi). Máy chủ có thể đã ghi nên không được gộp thêm.
  final bool attempted;

  final OutboxConflict? conflict;

  /// Lý do bỏ (`DiscardReason`): việc còn lại chỉ là ghi nhật ký rồi xóa thao tác.
  final String? discard;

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

  OutboxOp _with({
    String? op,
    Map<String, dynamic>? body,
    Map<String, dynamic>? preview,
    Map<String, dynamic>? base,
    DateTime? clientTimestamp,
    bool? attempted,
    OutboxConflict? conflict,
    bool clearConflict = false,
    String? discard,
  }) =>
      OutboxOp(
        localId: localId,
        op: op ?? this.op,
        groupId: groupId,
        ownerUserId: ownerUserId,
        createdAt: createdAt,
        body: body ?? this.body,
        preview: preview ?? this.preview,
        targetId: targetId,
        base: base ?? this.base,
        clientTimestamp: clientTimestamp ?? this.clientTimestamp,
        attempted: attempted ?? this.attempted,
        conflict: clearConflict ? null : (conflict ?? this.conflict),
        discard: discard ?? this.discard,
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
        'targetId': targetId,
        'base': base,
        'clientTimestamp': clientTimestamp?.toIso8601String(),
        'attempted': attempted,
        'conflict': conflict?.toJson(),
        'discard': discard,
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
        targetId: json['targetId'] as String?,
        base: json['base'] as Map<String, dynamic>?,
        clientTimestamp: json['clientTimestamp'] == null ? null : DateTime.parse(json['clientTimestamp'] as String),
        attempted: json['attempted'] as bool? ?? false,
        conflict: json['conflict'] == null ? null : OutboxConflict.fromJson(json['conflict'] as Map<String, dynamic>),
        discard: json['discard'] as String?,
      );
}

int _byCreation(OutboxOp a, OutboxOp b) {
  final byTime = a.createdAt.compareTo(b.createdAt);
  return byTime != 0 ? byTime : a.localId.compareTo(b.localId);
}

/// Sửa / xóa một thao tác không còn sửa được trên máy (spec G3-7 Mục 4.2, G3-8 quyết định 5).
class OutboxEditRejected implements Exception {
  const OutboxEditRejected([this.message = sentToServer]);

  static const sentToServer = 'Khoản chi vừa được gửi lên máy chủ. Cần có mạng để sửa.';
  static const awaitingServer = 'Thay đổi trước đang chờ máy chủ xác nhận. Cần có mạng để sửa tiếp.';
  static const inConflict = 'Khoản chi đang có xung đột — mở mục xung đột để xử lý.';
  static const pendingDelete = 'Khoản chi đang chờ xóa.';

  final String message;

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
      {...preview, 'id': localId, 'createdByUserId': ownerUserId, 'status': preview['status'] ?? 'ACTIVE'};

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
        // Đã gửi đi mà chưa rõ kết quả: máy chủ có thể đã ghi bản cũ — gộp vào cùng khóa thì bản sửa mất im lặng.
        if (op.attempted) throw const OutboxEditRejected(OutboxEditRejected.awaitingServer);
        await _store.putAll(Boxes.outbox, {
          localId: op._alive(body: body, preview: _normalize(preview, localId, op.ownerUserId)).toJson(),
        });
      });

  Future<void> remove(String localId) => _locked(() async {
        if (_sending.contains(localId)) throw const OutboxEditRejected();
        final json = await _store.get(Boxes.outbox, localId);
        if (json != null && OutboxOp.fromJson(json).attempted) {
          throw const OutboxEditRejected(OutboxEditRejected.awaitingServer);
        }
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

  /// Thao tác kế tiếp để gửi, đã đánh dấu "đang gửi" và ghi `attempted` xuống đĩa TRƯỚC khi trả về.
  /// Bỏ qua thao tác đang xung đột — chờ người dùng xử lý (spec G3-7 Mục 4.2, G3-8 Mục 4.2) — và các localId trong [skip].
  Future<OutboxOp?> beginSend(String ownerUserId, {Set<String> skip = const {}}) => _locked(() async {
        for (final op in await pending(ownerUserId)) {
          if (op.conflict != null || skip.contains(op.localId)) continue;
          if (_sending.add(op.localId)) {
            final marked = op._with(attempted: true);
            await _store.putAll(Boxes.outbox, {op.localId: marked.toJson()});
            _sendingChanges.add(null);
            return marked;
          }
        }
        return null;
      });

  Future<OutboxOp?> _changeFor(String ownerUserId, String expenseId) async {
    for (final op in await pending(ownerUserId)) {
      if (op.targetId == expenseId) return op;
    }
    return null;
  }

  /// Thao tác sửa/xóa đang có của một khoản chi (mỗi khoản tối đa một — spec G3-8, quyết định 4).
  Future<OutboxOp?> opForExpense(String ownerUserId, String expenseId) => _changeFor(ownerUserId, expenseId);

  void _assertEditable(OutboxOp op) {
    if (op.conflict != null) throw const OutboxEditRejected(OutboxEditRejected.inConflict);
    if (_sending.contains(op.localId) || op.attempted || op.discard != null) {
      throw const OutboxEditRejected(OutboxEditRejected.awaitingServer);
    }
  }

  /// Sửa một khoản chi đã đồng bộ. Đã có thao tác chưa gửi → gộp (giữ localId và base); `body` thay hẳn
  /// vì form luôn tính phần đổi so với `base` của thao tác đang có.
  Future<String> enqueueUpdate({
    required String groupId,
    required String ownerUserId,
    required Map<String, dynamic> base,
    required Map<String, dynamic> body,
    required Map<String, dynamic> preview,
    required DateTime clientTimestamp,
  }) =>
      _locked(() async {
        final expenseId = base['id'] as String;
        final normalized = {...preview, 'id': expenseId};
        final existing = await _changeFor(ownerUserId, expenseId);
        if (existing != null) {
          _assertEditable(existing);
          if (existing.op == OutboxOp.deleteExpense) throw const OutboxEditRejected(OutboxEditRejected.pendingDelete);
          final merged = existing._with(body: body, preview: normalized, clientTimestamp: clientTimestamp.toUtc());
          await _store.putAll(Boxes.outbox, {existing.localId: merged.toJson()});
          return existing.localId;
        }
        final localId = _newLocalId();
        final op = OutboxOp(
          localId: localId,
          op: OutboxOp.updateExpense,
          groupId: groupId,
          ownerUserId: ownerUserId,
          createdAt: _clock().toUtc(),
          body: body,
          preview: normalized,
          targetId: expenseId,
          base: base,
          clientTimestamp: clientTimestamp.toUtc(),
        );
        await _store.putAll(Boxes.outbox, {localId: op.toJson()});
        return localId;
      });

  /// Xóa một khoản chi đã đồng bộ; đang chờ sửa thì đổi thao tác đó thành xóa.
  Future<String> enqueueDelete({
    required String groupId,
    required String ownerUserId,
    required Map<String, dynamic> base,
    required DateTime clientTimestamp,
  }) =>
      _locked(() async {
        final expenseId = base['id'] as String;
        final existing = await _changeFor(ownerUserId, expenseId);
        if (existing != null) {
          _assertEditable(existing);
          if (existing.op == OutboxOp.deleteExpense) return existing.localId;
          final asDelete = existing._with(
            op: OutboxOp.deleteExpense,
            body: const {},
            preview: {...existing.base!},
            clientTimestamp: clientTimestamp.toUtc(),
          );
          await _store.putAll(Boxes.outbox, {existing.localId: asDelete.toJson()});
          return existing.localId;
        }
        final localId = _newLocalId();
        final op = OutboxOp(
          localId: localId,
          op: OutboxOp.deleteExpense,
          groupId: groupId,
          ownerUserId: ownerUserId,
          createdAt: _clock().toUtc(),
          body: const {},
          preview: {...base},
          targetId: expenseId,
          base: base,
          clientTimestamp: clientTimestamp.toUtc(),
        );
        await _store.putAll(Boxes.outbox, {localId: op.toJson()});
        return localId;
      });

  /// Máy chủ đã trả lời từ chối → khóa chưa được ghi, `attempted` về false (spec G3-8, Mục 4.2).
  Future<void> markConflict(
    String localId, {
    required String reason,
    required int status,
    required String message,
    required Map<String, dynamic>? server,
  }) =>
      _locked(() async {
        final json = await _store.get(Boxes.outbox, localId);
        if (json != null) {
          final conflict =
              OutboxConflict(reason: reason, status: status, message: message, server: server, at: _clock().toUtc());
          await _store.putAll(Boxes.outbox, {
            localId: OutboxOp.fromJson(json)._with(attempted: false, conflict: conflict).toJson(),
          });
        }
        _release(localId);
      });

  /// Đặt lý do bỏ; thao tác ở lại để bộ gửi ghi nhật ký rồi mới xóa. Không nhả "đang gửi": bộ gửi đi tiếp ngay.
  Future<OutboxOp?> markDiscard(String localId, String reason) => _locked(() async {
        final json = await _store.get(Boxes.outbox, localId);
        if (json == null) return null;
        final op = OutboxOp.fromJson(json)._with(discard: reason, attempted: false, clearConflict: true);
        await _store.putAll(Boxes.outbox, {localId: op.toJson()});
        return op;
      });

  /// Đặt bản máy chủ làm gốc mới ("rebase"): sau gộp tay, "Gửi lại", hoặc khi quy tắc cho gửi lại.
  /// Chỉ gọi sau khi máy chủ trả lời từ chối, nên khóa chưa được ghi → `attempted` về false.
  Future<OutboxOp?> rebase(
    String localId, {
    required Map<String, dynamic> server,
    Map<String, dynamic>? body,
    Map<String, dynamic>? preview,
    DateTime? clientTimestamp,
  }) =>
      _locked(() async {
        final json = await _store.get(Boxes.outbox, localId);
        if (json == null) return null;
        final current = OutboxOp.fromJson(json);
        final op = current._with(
          base: server,
          body: body,
          preview: preview == null ? null : {...preview, 'id': current.targetId},
          clientTimestamp: clientTimestamp?.toUtc(),
          attempted: false,
          clearConflict: true,
        );
        await _store.putAll(Boxes.outbox, {localId: op.toJson()});
        return op;
      });

  /// Phát thao tác [localId] mỗi khi hàng đợi đổi (null = đã rời hàng đợi).
  Stream<OutboxOp?> watchOne(String localId) => _watchValue(() => find(localId));

  /// Toàn cảnh hàng đợi của người đang đăng nhập — cho màn và dải trạng thái đồng bộ.
  Stream<OutboxSnapshot> watchSnapshot(Future<String?> Function() owner) => _watchValue(() async {
        final who = await owner();
        if (who == null) return const OutboxSnapshot(pending: [], dead: [], sendingIds: {});
        return OutboxSnapshot(pending: await pending(who), dead: await dead(who), sendingIds: {..._sending});
      });

  // StreamController thay vì `async*`: hủy `await for` không hủy được nguồn khi nguồn đang im lặng.
  Stream<T> _watchValue<T>(Future<T> Function() read) {
    StreamSubscription<void>? source;
    late final StreamController<T> controller;
    Future<void> emit() async {
      final value = await read();
      if (!controller.isClosed) controller.add(value);
    }

    controller = StreamController<T>(
      onListen: () {
        emit();
        source = watch().listen((_) => emit());
      },
      onCancel: () async => source?.cancel(),
    );
    return controller.stream;
  }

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

class OutboxSnapshot {
  const OutboxSnapshot({required this.pending, required this.dead, required this.sendingIds});

  final List<OutboxOp> pending;
  final List<OutboxOp> dead;
  final Set<String> sendingIds;

  /// Xung đột (sửa/xóa) và khoản tạo bị từ chối — người dùng phải quyết.
  List<OutboxOp> get needsAction => [...pending.where((o) => o.conflict != null), ...dead];
  List<OutboxOp> get sending => pending.where((o) => o.conflict == null && sendingIds.contains(o.localId)).toList();
  List<OutboxOp> get waiting => pending.where((o) => o.conflict == null && !sendingIds.contains(o.localId)).toList();
  int get total => pending.length + dead.length;
}
