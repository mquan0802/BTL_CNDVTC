import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../data/balances_service.dart';
import '../domain/open_settlements.dart';
import '../domain/settlement_detail.dart';

/// Thanh toán còn mở, đọc từ kho (không gọi API).
final openSettlementsProvider = StreamProvider.autoDispose.family<List<CachedSettlement>, String>(
  (ref, groupId) => ref.watch(groupFinanceRepositoryProvider).watchSettlements(groupId).map(openSettlements),
);

/// Gợi ý luôn lấy từ server; provider này không đụng kho.
final suggestionsProvider = FutureProvider.autoDispose.family<List<SettlementSuggestionItem>, String>(
  (ref, groupId) {
    ref.refetchOnReconnect();
    return ref.watch(balancesServiceProvider).getSuggestions(groupId);
  },
);

/// Chi tiết một thanh toán — luôn lấy mới, không cache offline. Màn chi tiết
/// chỉ mở khi có mạng (từ danh sách đã đồng bộ), và dữ liệu hiếm đổi giữa hai
/// lần mở nên không cần tầng kho riêng cho nó.
final settlementDetailProvider = FutureProvider.autoDispose.family<SettlementDetail, String>(
  (ref, settlementId) {
    ref.refetchOnReconnect();
    return ref.watch(balancesServiceProvider).getSettlement(settlementId);
  },
);

/// Số sự kiện ngân hàng về sau khi thanh toán đã kết thúc (spec cổng lắng nghe Mục 6.2).
final settlementBankWarningsProvider = FutureProvider.autoDispose.family<int, String>(
  (ref, settlementId) {
    ref.refetchOnReconnect();
    return ref.watch(balancesServiceProvider).getBankWarnings(settlementId);
  },
);
