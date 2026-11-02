import 'dart:async';
import 'dart:convert';

import 'package:group_expense/core/offline/storage/local_store.dart';

/// Kho giả cho widget test: I/O file thật của Hive không chạy ổn trong vùng
/// fake-async của `testWidgets`. Vẫn mã hóa JSON như bản thật và phải qua cùng
/// bộ test hợp đồng (`local_store_contract_test.dart`).
class InMemoryLocalStore implements LocalStore {
  final _data = {for (final b in Boxes.all) b: <String, String>{}};
  final _changes = StreamController<String>.broadcast();

  @override
  Future<Map<String, dynamic>?> get(String box, String key) async {
    final raw = _data[box]![key];
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  @override
  Future<List<Map<String, dynamic>>> getByPrefix(String box, String prefix) async => [
        for (final e in _data[box]!.entries)
          if (e.key.startsWith(prefix)) jsonDecode(e.value) as Map<String, dynamic>,
      ];

  @override
  Future<void> putAll(String box, Map<String, Map<String, dynamic>> entries) async {
    if (entries.isEmpty) return;
    _data[box]!.addAll(entries.map((k, v) => MapEntry(k, jsonEncode(v))));
    _changes.add(box);
  }

  @override
  Future<void> deleteAll(String box, Iterable<String> keys) async {
    if (keys.isEmpty) return;
    keys.forEach(_data[box]!.remove);
    _changes.add(box);
  }

  @override
  Future<void> deleteByPrefix(String box, String prefix) async {
    _data[box]!.removeWhere((k, _) => k.startsWith(prefix));
    _changes.add(box);
  }

  @override
  Future<void> clearAll() async {
    for (final box in Boxes.cache) {
      _data[box]!.clear();
      _changes.add(box);
    }
  }

  @override
  Stream<void> watch(List<String> boxes) => _changes.stream.where(boxes.contains).map((_) {});
}
