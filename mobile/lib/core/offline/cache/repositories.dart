import 'dart:async';

import '../../../features/groups/data/groups_service.dart';
import '../../../features/search/data/expense_search_service.dart';
import '../storage/local_store.dart';
import 'expense_filter.dart';
import 'group_finance.dart';
import 'group_sync_engine.dart';
import 'sync_models.dart';

/// Phát giá trị hiện tại, rồi phát lại mỗi khi một trong [boxes] đổi. Dùng
/// StreamController thay vì `async*` + `await for`: cancel của `await for` không
/// hủy được subscription nguồn khi nguồn đang im lặng, khiến `sub.cancel()` treo.
Stream<T> _watchStore<T>(LocalStore store, List<String> boxes, Future<T> Function() read) {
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
      source = store.watch(boxes).listen((_) => emit());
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
}

class GroupFinanceRepository {
  GroupFinanceRepository(this._store);

  final LocalStore _store;

  Stream<FilteredExpenses> watchExpenses(String groupId, ExpenseSearchFilter filter) =>
      _watchStore(_store, const [Boxes.expenses], () async {
        final items = applyExpenseFilter(await readCachedExpenses(_store, groupId), filter);
        return FilteredExpenses(items: items, totalAmount: sumAmounts(items), totalCount: items.length);
      });

  Stream<GroupFinanceSummary> watchFinance(String groupId) => _watchStore(
        _store,
        const [Boxes.expenses, Boxes.settlements, Boxes.groups, Boxes.syncMeta],
        () async {
          final detailJson = await _store.get(Boxes.groups, Boxes.detailKey(groupId));
          final metaJson = await _store.get(Boxes.syncMeta, groupId);
          return summarizeGroup(
            await readCachedExpenses(_store, groupId),
            await readCachedSettlements(_store, groupId),
            members: detailJson == null ? const [] : GroupDetail.fromJson(detailJson).members,
            synced: metaJson != null && SyncMeta.fromJson(metaJson).lastSyncedAt != null,
          );
        },
      );

  Stream<List<CachedSettlement>> watchSettlements(String groupId) =>
      _watchStore(_store, const [Boxes.settlements], () => readCachedSettlements(_store, groupId));
}
