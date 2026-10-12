import '../../../features/groups/data/ledger_service.dart';
import '../storage/local_store.dart';

/// Trang nhật ký mới nhất đã tải, để xem khi ngoại tuyến (spec G3-7, Mục 6.4).
class CachedLedger {
  const CachedLedger({required this.page, required this.fetchedAt});

  final LedgerPage page;
  final DateTime fetchedAt;

  factory CachedLedger.fromJson(Map<String, dynamic> json) => CachedLedger(
        page: LedgerPage.fromJson(json),
        fetchedAt: DateTime.parse(json['fetchedAt'] as String),
      );
}

Future<void> saveLedger(LocalStore store, String groupId, LedgerPage page, {DateTime? now}) =>
    store.putAll(Boxes.groups, {
      Boxes.ledgerKey(groupId): {...page.toJson(), 'fetchedAt': (now ?? DateTime.now()).toUtc().toIso8601String()},
    });
