import '../../../features/expenses/data/expenses_service.dart';
import '../queue/outbox_store.dart';

/// Nguồn của một dòng khoản chi: kho bản sao, hay hàng đợi (spec G3-7 Mục 4.3, G3-8 Mục 6).
enum SyncState { synced, pending, sending, dead, pendingDelete, conflict }

/// Một khoản chi trong kho. Tái dùng `ExpenseSummary` cho giao diện; thêm mô tả để tìm kiếm.
class CachedExpense {
  const CachedExpense({
    required this.summary,
    required this.description,
    this.receiptUrl,
    this.categoryId,
    this.syncState = SyncState.synced,
    this.op,
  });

  final ExpenseSummary summary;
  final String? description;

  /// Ảnh hóa đơn (Cloudinary) — để mọi thành viên xem được từ danh sách, không chỉ người tạo ở màn sửa.
  final String? receiptUrl;

  /// Danh mục của nhóm (không bắt buộc) — tên tra ở `groupCategoriesProvider`.
  final String? categoryId;
  final SyncState syncState;

  /// Thao tác hàng đợi gắn với dòng này (tạo, sửa, xóa); null với dòng đã đồng bộ không có thay đổi chờ.
  final OutboxOp? op;

  /// Khoản tạo bị từ chối và khoản chờ xóa hiện trong danh sách nhưng không tính vào số liệu
  /// (spec G3-7 quyết định 9, G3-8 Mục 6).
  bool get counts => syncState != SyncState.dead && syncState != SyncState.pendingDelete;

  factory CachedExpense.fromJson(Map<String, dynamic> json, {SyncState syncState = SyncState.synced, OutboxOp? op}) =>
      CachedExpense(
        summary: ExpenseSummary.fromJson(json),
        description: json['description'] as String?,
        receiptUrl: json['receiptUrl'] as String?,
        categoryId: json['categoryId'] as String?,
        syncState: syncState,
        op: op,
      );
}

class CachedSettlement {
  const CachedSettlement({
    required this.id,
    required this.payerMemberId,
    required this.payeeMemberId,
    required this.amount,
    required this.status,
  });

  final String id;
  final String payerMemberId;
  final String payeeMemberId;
  final String amount;
  final String status;

  factory CachedSettlement.fromJson(Map<String, dynamic> json) => CachedSettlement(
        id: json['id'] as String,
        payerMemberId: json['payerMemberId'] as String,
        payeeMemberId: json['payeeMemberId'] as String,
        amount: json['amount'] as String,
        status: json['status'] as String,
      );
}

class SyncMeta {
  const SyncMeta({this.revision = 0, this.lastSyncedAt, this.lastSyncFailed = false});

  static const empty = SyncMeta();

  final int revision;
  final DateTime? lastSyncedAt;
  final bool lastSyncFailed;

  SyncMeta copyWith({int? revision, DateTime? lastSyncedAt, bool? lastSyncFailed}) => SyncMeta(
        revision: revision ?? this.revision,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
        lastSyncFailed: lastSyncFailed ?? this.lastSyncFailed,
      );

  factory SyncMeta.fromJson(Map<String, dynamic> json) => SyncMeta(
        revision: json['revision'] as int? ?? 0,
        lastSyncedAt: json['lastSyncedAt'] == null ? null : DateTime.parse(json['lastSyncedAt'] as String),
        lastSyncFailed: json['lastSyncFailed'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'revision': revision,
        'lastSyncedAt': lastSyncedAt?.toIso8601String(),
        'lastSyncFailed': lastSyncFailed,
      };
}

class ChangesPage {
  const ChangesPage({required this.expenses, required this.settlements, required this.revision, required this.hasMore});

  final List<Map<String, dynamic>> expenses;
  final List<Map<String, dynamic>> settlements;
  final int revision;
  final bool hasMore;

  factory ChangesPage.fromJson(Map<String, dynamic> json) => ChangesPage(
        expenses: (json['expenses'] as List<dynamic>).cast<Map<String, dynamic>>(),
        settlements: (json['settlements'] as List<dynamic>).cast<Map<String, dynamic>>(),
        revision: json['revision'] as int,
        hasMore: json['hasMore'] as bool,
      );
}
