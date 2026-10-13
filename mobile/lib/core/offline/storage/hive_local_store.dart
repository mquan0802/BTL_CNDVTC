import 'dart:convert';

import 'package:hive_ce_flutter/hive_flutter.dart';

import 'local_store.dart';

/// Giá trị lưu dạng chuỗi JSON: tránh lỗi ép kiểu `Map<dynamic, dynamic>` khi Hive
/// đọc map lồng nhau, và không cần code-gen adapter.
class HiveLocalStore implements LocalStore {
  HiveLocalStore._(this._boxes);

  final Map<String, Box<String>> _boxes;

  static Future<HiveLocalStore> open() async {
    await Hive.initFlutter();
    return _openBoxes();
  }

  static Future<HiveLocalStore> openAt(String path) async {
    Hive.init(path);
    return _openBoxes();
  }

  static Future<HiveLocalStore> _openBoxes() async {
    final boxes = <String, Box<String>>{};
    for (final name in Boxes.all) {
      // Hive ghi nối đuôi file; dọn sớm để file không phình khi upsert nhiều.
      boxes[name] = await Hive.openBox<String>(name, compactionStrategy: (entries, deleted) => deleted > 50);
    }
    return HiveLocalStore._(boxes);
  }

  Box<String> _box(String name) => _boxes[name]!;

  Future<void> close() => Hive.close();

  @override
  Future<Map<String, dynamic>?> get(String box, String key) async {
    final raw = _box(box).get(key);
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  @override
  Future<List<Map<String, dynamic>>> getByPrefix(String box, String prefix) async {
    final b = _box(box);
    return [
      for (final key in b.keys)
        if (key is String && key.startsWith(prefix)) jsonDecode(b.get(key)!) as Map<String, dynamic>,
    ];
  }

  @override
  Future<void> putAll(String box, Map<String, Map<String, dynamic>> entries) async {
    if (entries.isEmpty) return;
    await _box(box).putAll(entries.map((k, v) => MapEntry(k, jsonEncode(v))));
  }

  @override
  Future<void> deleteAll(String box, Iterable<String> keys) async {
    if (keys.isEmpty) return;
    await _box(box).deleteAll(keys);
  }

  @override
  Future<void> deleteByPrefix(String box, String prefix) async {
    final b = _box(box);
    await b.deleteAll(b.keys.where((k) => k is String && k.startsWith(prefix)).toList());
  }

  @override
  Future<void> clearAll() async {
    for (final name in Boxes.cache) {
      await _box(name).clear();
    }
  }

  @override
  Stream<void> watch(List<String> boxes) => mergeChanges([for (final name in boxes) _box(name).watch()]);
}
