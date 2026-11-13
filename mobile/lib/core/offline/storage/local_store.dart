import 'dart:async';

/// Kho cục bộ dạng key → JSON map. Dữ liệu theo nhóm dùng key có tiền tố `<groupId>|`.
abstract class LocalStore {
  Future<Map<String, dynamic>?> get(String box, String key);
  Future<List<Map<String, dynamic>>> getByPrefix(String box, String prefix);
  Future<void> putAll(String box, Map<String, Map<String, dynamic>> entries);
  Future<void> deleteAll(String box, Iterable<String> keys);
  Future<void> deleteByPrefix(String box, String prefix);

  /// Xóa mọi box trong [Boxes.cache] (đổi phiên đăng nhập). Hàng đợi giữ nguyên: khoản chi
  /// chưa gửi phải sống qua đăng xuất, và mỗi mục đã mang `ownerUserId` (spec G3-7, quyết định 6).
  Future<void> clearAll();

  /// Phát một sự kiện mỗi khi bất kỳ box nào trong [boxes] thay đổi.
  Stream<void> watch(List<String> boxes);
}

abstract final class Boxes {
  static const groups = 'groups';
  static const expenses = 'expenses';
  static const settlements = 'settlements';
  static const syncMeta = 'sync_meta';

  /// Bản lưu của màn chỉ-đọc được offline (danh sách thiết bị, cấu hình ngân hàng) — `fetchWithCache`.
  static const apiCache = 'api_cache';

  /// Hàng đợi thao tác chờ gửi và hàng đợi chết (G3-7). Key là `localId`.
  static const outbox = 'outbox';
  static const outboxDead = 'outbox_dead';

  /// Cài đặt chung (tên, logo, màu) — không thuộc tài khoản nào nên không nằm trong [cache]:
  /// đăng xuất lúc offline thì màn đăng nhập vẫn đúng logo và màu.
  static const appSettings = 'app_settings';

  /// Tùy chọn hiển thị của máy này (ẩn số tiền...) — ngoài [cache] nên đăng xuất không mất.
  static const uiPrefs = 'ui_prefs';

  /// Bản sao dữ liệu máy chủ — phần `clearAll` xóa.
  static const cache = [groups, expenses, settlements, syncMeta, apiCache];
  static const all = [...cache, outbox, outboxDead, appSettings, uiPrefs];

  static String itemKey(String groupId, String id) => '$groupId|$id';
  static String groupPrefix(String groupId) => '$groupId|';

  static const listKey = 'list';
  static String detailKey(String groupId) => 'detail|$groupId';

  /// Trang nhật ký mới nhất của nhóm, trong box `groups`.
  static String ledgerKey(String groupId) => 'ledger|$groupId';

  /// Key trong `sync_meta` cho mốc đồng bộ của danh sách nhóm.
  static const groupsMetaKey = '__groups__';

  /// Độ lệch giờ máy chủ − giờ máy (G3-8), trong `sync_meta`.
  static const clockKey = '__clock__';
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
