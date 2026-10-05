import '../../../core/offline/cache/sync_models.dart';

/// Thanh toán còn mở: yêu cầu chờ người nợ (PENDING) và bản ghi chờ xác nhận (AWAITING_CONFIRMATION).
/// COMPLETED, REJECTED, CANCELLED là trạng thái cuối nên bỏ qua.
List<CachedSettlement> openSettlements(Iterable<CachedSettlement> all) =>
    all.where((s) => s.status == 'PENDING' || s.status == 'AWAITING_CONFIRMATION').toList();
