import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/groups/data/groups_service.dart';
import '../../network/dio_client.dart';
import '../storage/local_store.dart';
import 'group_finance.dart';
import 'network_status.dart';
import 'group_sync_engine.dart';
import 'repositories.dart';
import 'sync_api.dart';
import 'sync_models.dart';

/// Override trong `main.dart` bằng `HiveLocalStore`, trong test bằng `InMemoryLocalStore`.
final localStoreProvider = Provider<LocalStore>(
  (ref) => throw UnimplementedError('localStoreProvider phải được override'),
);

final syncApiProvider = Provider<SyncApi>((ref) => SyncApi(dio: ref.watch(dioProvider)));

final groupSyncEngineProvider = Provider<GroupSyncEngine>(
  (ref) => GroupSyncEngine(
    store: ref.watch(localStoreProvider),
    syncApi: ref.watch(syncApiProvider),
    groups: ref.watch(groupsServiceProvider),
    serverReachable: () =>
        ref.read(deviceOnlineProvider) && ref.read(networkStatusProvider) != NetworkStatus.offline,
  ),
);

final groupsRepositoryProvider = Provider<GroupsRepository>((ref) => GroupsRepository(ref.watch(localStoreProvider)));

final groupFinanceRepositoryProvider =
    Provider<GroupFinanceRepository>((ref) => GroupFinanceRepository(ref.watch(localStoreProvider)));

final myGroupsProvider = StreamProvider.autoDispose<List<GroupSummary>?>(
  (ref) => ref.watch(groupsRepositoryProvider).watchMyGroups(),
);

final groupDetailProvider = StreamProvider.autoDispose.family<GroupDetail?, String>(
  (ref, groupId) => ref.watch(groupsRepositoryProvider).watchGroupDetail(groupId),
);

final groupFinanceProvider = StreamProvider.autoDispose.family<GroupFinanceSummary, String>(
  (ref, groupId) => ref.watch(groupFinanceRepositoryProvider).watchFinance(groupId),
);

/// Key là groupId, hoặc `Boxes.groupsMetaKey` cho danh sách nhóm.
final groupSyncMetaProvider = StreamProvider.autoDispose.family<SyncMeta, String>(
  (ref, key) => ref.watch(groupsRepositoryProvider).watchSyncMeta(key),
);

/// Màn chi tiết nhóm `ref.watch` provider này để mỗi lần mở nhóm chạy một lượt
/// đồng bộ có đối chiếu số dư (quyết định 6 của spec).
final groupOpenRefreshProvider = FutureProvider.autoDispose.family<void, String>(
  (ref, groupId) => ref.read(groupSyncEngineProvider).refresh(groupId, verify: true),
);

final myGroupsOpenRefreshProvider = FutureProvider.autoDispose<void>(
  (ref) => ref.read(groupSyncEngineProvider).syncMyGroups(),
);

/// Dùng chung tên box ở nơi khác qua provider này để tránh import thẳng `local_store.dart`.
const groupsMetaKey = Boxes.groupsMetaKey;
