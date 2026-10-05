import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../data/balances_service.dart';
import '../domain/open_settlements.dart';

/// Thanh toán còn mở, đọc từ kho (không gọi API).
final openSettlementsProvider = StreamProvider.autoDispose.family<List<CachedSettlement>, String>(
  (ref, groupId) => ref.watch(groupFinanceRepositoryProvider).watchSettlements(groupId).map(openSettlements),
);

/// Gợi ý luôn lấy từ server; provider này không đụng kho.
final suggestionsProvider = FutureProvider.autoDispose.family<List<SettlementSuggestionItem>, String>(
  (ref, groupId) => ref.watch(balancesServiceProvider).getSuggestions(groupId),
);
