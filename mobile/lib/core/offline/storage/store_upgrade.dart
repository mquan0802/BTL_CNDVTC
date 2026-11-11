import 'local_store.dart';

/// G3-8: khoản chi trong kho từ trước G3-8 thiếu `version`/`splitType`/`receiptUrl`/`updatedAt` nên không sửa
/// ngoại tuyến được — xóa bản sao và mốc revision để lượt đồng bộ sau tải lại từ đầu. Không đụng hàng đợi.
/// Kiểm theo dữ liệu, không theo khóa phiên bản: `clearAll()` xóa cả `sync_meta` (spec G3-8, Mục 4.4).
Future<void> upgradeLocalStore(LocalStore store) async {
  final expenses = await store.getByPrefix(Boxes.expenses, '');
  if (!expenses.any((e) => !e.containsKey('version'))) return;
  final clock = await store.get(Boxes.syncMeta, Boxes.clockKey);
  await store.deleteByPrefix(Boxes.expenses, '');
  await store.deleteByPrefix(Boxes.settlements, '');
  await store.deleteByPrefix(Boxes.syncMeta, '');
  if (clock != null) await store.putAll(Boxes.syncMeta, {Boxes.clockKey: clock});
}
