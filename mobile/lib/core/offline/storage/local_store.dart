import 'dart:async';

/// Kho cục bộ dạng key → JSON map. Bốn box cố định; dữ liệu theo nhóm dùng key
/// có tiền tố `<groupId>|`, nhờ vậy đăng xuất xóa sạch được bằng `clearAll`.
abstract class LocalStore {
  Future<Map<String, dynamic>?> get(String box, String key);
  Future<List<Map<String, dynamic>>> getByPrefix(String box, String prefix);
  Future<void> putAll(String box, Map<String, Map<String, dynamic>> entries);
  Future<void> deleteAll(String box, Iterable<String> keys);
  Future<void> deleteByPrefix(String box, String prefix);
  Future<void> clearAll();

  /// Phát một sự kiện mỗi khi bất kỳ box nào trong [boxes] thay đổi.
  Stream<void> watch(List<String> boxes);
}

abstract final class Boxes {
  static const groups = 'groups';
  static const expenses = 'expenses';
  static const settlements = 'settlements';
  static const syncMeta = 'sync_meta';
  static const all = [groups, expenses, settlements, syncMeta];

  static String itemKey(String groupId, String id) => '$groupId|$id';
  static String groupPrefix(String groupId) => '$groupId|';

  static const listKey = 'list';
  static String detailKey(String groupId) => 'detail|$groupId';

  /// Key trong `sync_meta` cho mốc đồng bộ của danh sách nhóm.
  static const groupsMetaKey = '__groups__';
}

Stream<void> mergeChanges(List<Stream<Object?>> streams) {
  final subscriptions = <StreamSubscription<Object?>>[];
  late final StreamController<void> controller;
  controller = StreamController<void>(
    onListen: () {
      for (final s in streams) {
        subscriptions.add(s.listen((_) => controller.add(null)));
      }
    },
    onCancel: () async {
      for (final s in subscriptions) {
        await s.cancel();
      }
    },
  );
  return controller.stream;
}
