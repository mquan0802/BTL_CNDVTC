import 'dart:async';

import '../../../features/groups/data/groups_service.dart';
import '../../../features/search/data/expense_search_service.dart';
import '../queue/outbox_store.dart';
import '../storage/local_store.dart';
import 'expense_filter.dart';
import 'group_finance.dart';
import 'group_sync_engine.dart';
import 'ledger_cache.dart';
import 'sync_models.dart';

/// Phát giá trị hiện tại, rồi phát lại mỗi khi một trong [boxes] đổi. Dùng
/// StreamController thay vì `async*` + `await for`: cancel của `await for` không
/// hủy được subscription nguồn khi nguồn đang im lặng, khiến `sub.cancel()` treo.
Stream<T> _watchStore<T>(LocalStore store, List<String> boxes, Future<T> Function() read, {Stream<void>? extra}) {
  StreamSubscription<void>? source;
  Future<void> pending = Future.value();
  late final StreamController<T> controller;

  // Các lần đọc nối tiếp nhau để giá trị phát ra luôn đúng thứ tự thay đổi của kho.
  // Lỗi đọc (ví dụ dữ liệu hỏng trong kho) phải đẩy ra stream; nếu nuốt đi thì màn hình treo ở trạng thái đang tải.
  void emit() {
    pending = pending.then((_) async {
      if (controller.isClosed) return;
      try {
        controller.add(await read());
      } on Object catch (e, st) {
        controller.addError(e, st);
      }
    });
  }

  controller = StreamController<T>(
    onListen: () {
      emit();
      source = (extra == null ? store.watch(boxes) : mergeChanges([store.watch(boxes), extra])).listen((_) => emit());
    },
    onCancel: () async {
      await source?.cancel();
    },
  );
  return controller.stream;
}

class FilteredExpenses {
  const FilteredExpenses({required this.items, required this.totalAmount, required this.totalCount});

  final List<CachedExpense> items;
  final String totalAmount;
  final int totalCount;
}

class GroupsRepository {
  GroupsRepository(this._store);

  final LocalStore _store;

  /// null = máy chưa từng tải danh sách nhóm (khác danh sách rỗng).
  Stream<List<GroupSummary>?> watchMyGroups() => _watchStore(_store, const [Boxes.groups], () async {
        final json = await _store.get(Boxes.groups, Boxes.listKey);
        if (json == null) return null;
        return (json['items'] as List<dynamic>).cast<Map<String, dynamic>>().map(GroupSummary.fromJson).toList();
      });

  Stream<GroupDetail?> watchGroupDetail(String groupId) => _watchStore(_store, const [Boxes.groups], () async {
        final json = await _store.get(Boxes.groups, Boxes.detailKey(groupId));
        return json == null ? null : GroupDetail.fromJson(json);
      });

  Stream<SyncMeta> watchSyncMeta(String key) => _watchStore(_store, const [Boxes.syncMeta], () async {
        final json = await _store.get(Boxes.syncMeta, key);
        return json == null ? SyncMeta.empty : SyncMeta.fromJson(json);
      });

  Stream<CachedLedger?> watchLedger(String groupId) => _watchStore(_store, const [Boxes.groups], () async {
        final json = await _store.get(Boxes.groups, Boxes.ledgerKey(groupId));
        return json == null ? null : CachedLedger.fromJson(json);
      });
}

class GroupFinanceRepository {
  GroupFinanceRepository(this._store, {OutboxStore? outbox, Future<String?> Function()? currentUserId})
      : _outbox = outbox,
        _currentUserId = currentUserId ?? (() async => null);

  final LocalStore _store;
  final OutboxStore? _outbox;
  final Future<String?> Function() _currentUserId;

  /// Bản đã đồng bộ + mục hàng đợi của người đang đăng nhập (spec G3-7 Mục 4.3, G3-8 Mục 6).
  Future<List<CachedExpense>> _readWithQueue(String groupId) async {
    final synced = await readCachedExpenses(_store, groupId);
    final outbox = _outbox;
    final owner = outbox == null ? null : await _currentUserId();
    if (outbox == null || owner == null) return synced;
    final ops = await outbox.pending(owner, groupId: groupId);
    final changes = {
      for (final op in ops)
        if (op.targetId != null) op.targetId!: op,
    };
    SyncState liveState(OutboxOp op) => outbox.isSending(op.localId) ? SyncState.sending : SyncState.pending;

    // Xung đột tính theo bản trong kho (sự thật hiện tại); chờ xóa không tính; chờ sửa tính theo bản đã sửa.
    CachedExpense withChange(CachedExpense row) {
      final op = changes[row.summary.id];
      if (op == null || op.discard != null) return row;
      if (op.conflict != null) {
        return CachedExpense(summary: row.summary, description: row.description, categoryId: row.categoryId, syncState: SyncState.conflict, op: op);
      }
      if (op.op == OutboxOp.deleteExpense) {
        return CachedExpense(
            summary: row.summary, description: row.description, categoryId: row.categoryId, syncState: SyncState.pendingDelete, op: op);
      }
      return CachedExpense.fromJson(op.preview, syncState: liveState(op), op: op);
    }

    return [
      for (final row in synced) withChange(row),
      for (final op in ops)
        if (op.op == OutboxOp.createExpense) CachedExpense.fromJson(op.preview, syncState: liveState(op), op: op),
      for (final op in await outbox.dead(owner, groupId: groupId))
        CachedExpense.fromJson(op.preview, syncState: SyncState.dead, op: op),
    ];
  }

  Stream<FilteredExpenses> watchExpenses(String groupId, ExpenseSearchFilter filter) => _watchStore(
        _store,
        const [Boxes.expenses],
        () async {
          final items = applyExpenseFilter(await _readWithQueue(groupId), filter);
          return FilteredExpenses(
            items: items,
            totalAmount: sumAmounts(items),
            totalCount: items.where((e) => e.counts).length,
          );
        },
        extra: _outbox?.watch(),
      );

  Stream<GroupFinanceSummary> watchFinance(String groupId) => _watchStore(
        _store,
        const [Boxes.expenses, Boxes.settlements, Boxes.groups, Boxes.syncMeta],
        () async {
          final detailJson = await _store.get(Boxes.groups, Boxes.detailKey(groupId));
          final metaJson = await _store.get(Boxes.syncMeta, groupId);
          return summarizeGroup(
            await _readWithQueue(groupId),
            await readCachedSettlements(_store, groupId),
            members: detailJson == null ? const [] : GroupDetail.fromJson(detailJson).members,
            synced: metaJson != null && SyncMeta.fromJson(metaJson).lastSyncedAt != null,
          );
        },
        extra: _outbox?.watch(),
      );

  /// Nhóm còn thao tác chờ gửi — một điều kiện của nhãn "tạm tính".
  Stream<bool> watchHasPending(String groupId) {
    final outbox = _outbox;
    if (outbox == null) return Stream.value(false);
    return _watchStore(_store, const <String>[], () async {
      final owner = await _currentUserId();
      return owner != null && (await outbox.pending(owner, groupId: groupId)).isNotEmpty;
    }, extra: outbox.watch());
  }

  Stream<List<CachedSettlement>> watchSettlements(String groupId) =>
      _watchStore(_store, const [Boxes.settlements], () => readCachedSettlements(_store, groupId));
}
