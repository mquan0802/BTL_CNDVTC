import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../features/groups/data/groups_service.dart';
import '../../logging/app_logger.dart';
import '../../network/api_exception.dart';
import '../storage/local_store.dart';
import 'group_finance.dart';
import 'sync_api.dart';
import 'sync_models.dart';

Future<List<CachedExpense>> readCachedExpenses(LocalStore store, String groupId) async =>
    (await store.getByPrefix(Boxes.expenses, Boxes.groupPrefix(groupId))).map(CachedExpense.fromJson).toList();

Future<List<CachedSettlement>> readCachedSettlements(LocalStore store, String groupId) async =>
    (await store.getByPrefix(Boxes.settlements, Boxes.groupPrefix(groupId))).map(CachedSettlement.fromJson).toList();

/// Kéo thay đổi của nhóm từ máy chủ về kho (Mục 5.1 của spec G3-6). Không bao giờ
/// ném lỗi ra ngoài: màn hình luôn đọc kho, lỗi chỉ thể hiện qua `lastSyncFailed`.
class GroupSyncEngine {
  GroupSyncEngine({
    required LocalStore store,
    required SyncApi syncApi,
    required GroupsService groups,
    DateTime Function()? clock,
    bool Function()? serverReachable,
  })  : _store = store,
        _syncApi = syncApi,
        _groups = groups,
        _clock = clock ?? DateTime.now,
        _serverReachable = serverReachable ?? (() => true);

  final LocalStore _store;
  final SyncApi _syncApi;
  final GroupsService _groups;
  final DateTime Function() _clock;
  final bool Function() _serverReachable;

  final _running = <String, Future<void>>{};
  Future<void>? _groupsRunning;

  /// Tăng mỗi lần đổi phiên đăng nhập. Lượt kéo bắt đầu ở phiên cũ mà trả về sau đó thì bỏ kết quả,
  /// không ghi dữ liệu tài khoản trước vào kho của tài khoản sau.
  int _generation = 0;

  /// Gọi ngay sau `LocalStore.clearAll()` khi đăng nhập/đăng xuất.
  void resetSession() {
    _generation++;
    _running.clear();
    _groupsRunning = null;
  }

  /// Ném khi phiên đã đổi kể từ lúc lượt kéo bắt đầu — gọi sau mỗi lần chờ mạng, trước khi ghi kho.
  void _checkSession(int generation) {
    if (generation != _generation) throw const _StaleSession();
  }

  /// Lần gọi tự động (mở màn hình, timer) bị bỏ qua khi server không phản hồi — đọc kho là đủ.
  /// `force` dành cho người dùng chủ động bấm thử lại / kéo làm mới.
  /// Gọi trùng khi nhóm đang có lượt chạy thì nhận lại chính lượt đó.
  /// Callback của `whenComplete` dùng thân khối: `_running.remove` trả về chính Future này,
  /// nếu dùng `=>` thì `whenComplete` tự đợi mình và treo mãi.
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) {
    if (!force && !_serverReachable()) return Future.value();
    final generation = _generation;
    return _running[groupId] ??= _refresh(groupId, verify, generation).whenComplete(() {
      if (generation == _generation) _running.remove(groupId);
    });
  }

  Future<void> syncMyGroups({bool force = false}) {
    if (!force && !_serverReachable()) return Future.value();
    final generation = _generation;
    return _groupsRunning ??= _syncMyGroups(force, generation).whenComplete(() {
      if (generation == _generation) _groupsRunning = null;
    });
  }

  Future<SyncMeta> readMeta(String key) async {
    final json = await _store.get(Boxes.syncMeta, key);
    return json == null ? SyncMeta.empty : SyncMeta.fromJson(json);
  }

  Future<void> _writeMeta(String key, SyncMeta meta) => _store.putAll(Boxes.syncMeta, {key: meta.toJson()});

  Future<void> _putIfChanged(String box, String key, Map<String, dynamic> value) async {
    final current = await _store.get(box, key);
    if (current != null && jsonEncode(current) == jsonEncode(value)) return;
    await _store.putAll(box, {key: value});
  }

  Future<void> _refresh(String groupId, bool verify, int generation) async {
    try {
      final detail = await _groups.getDetail(groupId);
      _checkSession(generation);
      await _putIfChanged(Boxes.groups, Boxes.detailKey(groupId), detail.toJson());
      await _pullChanges(groupId, generation);
      if (verify) await _verify(groupId, generation);
      await _writeMeta(groupId, (await readMeta(groupId)).copyWith(lastSyncedAt: _clock(), lastSyncFailed: false));
    } on _StaleSession {
      return;
    } on Object catch (e) {
      if (generation != _generation) return;
      final status = _statusCode(e);
      if (status == 403 || status == 404) {
        await _purge(groupId);
        return;
      }
      AppLogger.warning('Đồng bộ nhóm $groupId thất bại: $e', context: 'Sync');
      await _writeMeta(groupId, (await readMeta(groupId)).copyWith(lastSyncFailed: true));
    }
  }

  Future<void> _pullChanges(String groupId, int generation) async {
    var meta = await readMeta(groupId);
    for (;;) {
      final page = await _syncApi.getChanges(groupId, since: meta.revision);
      _checkSession(generation);
      final deleted = <String>[];
      final upserts = <String, Map<String, dynamic>>{};
      for (final e in page.expenses) {
        final key = Boxes.itemKey(groupId, e['id'] as String);
        if (e['status'] == 'DELETED') {
          deleted.add(key);
        } else {
          upserts[key] = e;
        }
      }
      await _store.deleteAll(Boxes.expenses, deleted);
      await _store.putAll(Boxes.expenses, upserts);
      await _store.putAll(Boxes.settlements, {
        for (final s in page.settlements) Boxes.itemKey(groupId, s['id'] as String): s,
      });
      // Lưu revision SAU khi đã ghi xong trang: mất mạng giữa chừng thì lần sau đi tiếp đúng chỗ.
      meta = meta.copyWith(revision: page.revision);
      await _writeMeta(groupId, meta);
      if (!page.hasMore) return;
    }
  }

  /// Đối chiếu số dư tự tính với máy chủ; lệch thì kéo lại toàn bộ nhóm.
  // ponytail: một thay đổi lên server đúng giữa lúc kéo delta và lúc gọi /balances
  // sẽ gây lệch giả → kéo lại thừa một lần, vô hại. Thêm revision vào /balances nếu thấy kéo lại nhiều.
  Future<void> _verify(String groupId, int generation) async {
    final server = await _groups.getBalances(groupId);
    _checkSession(generation);
    final local = computeGroupBalances(
      await readCachedExpenses(_store, groupId),
      await readCachedSettlements(_store, groupId),
    );
    if (sameBalances(local, server)) return;

    AppLogger.warning('Số dư nhóm $groupId lệch máy chủ, tải lại toàn bộ. local=$local server=$server', context: 'Sync');
    await _store.deleteByPrefix(Boxes.expenses, Boxes.groupPrefix(groupId));
    await _store.deleteByPrefix(Boxes.settlements, Boxes.groupPrefix(groupId));
    await _writeMeta(groupId, (await readMeta(groupId)).copyWith(revision: 0));
    await _pullChanges(groupId, generation);
  }

  Future<void> _purge(String groupId) async {
    await _store.deleteByPrefix(Boxes.expenses, Boxes.groupPrefix(groupId));
    await _store.deleteByPrefix(Boxes.settlements, Boxes.groupPrefix(groupId));
    await _store.deleteAll(Boxes.groups, [Boxes.detailKey(groupId), Boxes.ledgerKey(groupId)]);
    await _store.deleteAll(Boxes.syncMeta, [groupId]);
    final list = await _store.get(Boxes.groups, Boxes.listKey);
    if (list != null) {
      final items = (list['items'] as List<dynamic>).where((g) => (g as Map<String, dynamic>)['id'] != groupId).toList();
      await _store.putAll(Boxes.groups, {
        Boxes.listKey: {'items': items},
      });
    }
  }

  Future<void> _syncMyGroups(bool force, int generation) async {
    try {
      final groups = await _groups.listMyGroups();
      _checkSession(generation);
      await _putIfChanged(Boxes.groups, Boxes.listKey, {
        'items': [for (final g in groups) g.toJson()],
      });
      await _writeMeta(Boxes.groupsMetaKey, SyncMeta(lastSyncedAt: _clock()));
      _checkSession(generation);
      await Future.wait(groups.map((g) => refresh(g.id, force: force)));
    } on _StaleSession {
      return;
    } on Object catch (e) {
      if (generation != _generation) return;
      AppLogger.warning('Đồng bộ danh sách nhóm thất bại: $e', context: 'Sync');
      await _writeMeta(Boxes.groupsMetaKey, (await readMeta(Boxes.groupsMetaKey)).copyWith(lastSyncFailed: true));
    }
  }

  int? _statusCode(Object e) {
    if (e is DioException && e.error is ApiException) return (e.error! as ApiException).statusCode;
    return null;
  }
}

class _StaleSession implements Exception {
  const _StaleSession();
}
