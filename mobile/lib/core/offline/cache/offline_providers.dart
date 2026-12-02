import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/groups/data/groups_service.dart';
import '../../../features/profile/presentation/user_profile_notifier.dart';
import '../../auth/auth_service.dart';
import '../../network/dio_client.dart';
import '../queue/outbox_store.dart';
import '../storage/local_store.dart';
import '../sync/outbox_api.dart';
import '../sync/outbox_sender.dart';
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

/// Id người đang đăng nhập. Đọc `.value` (trạng thái hiện có), không phải `.future`:
/// `.future` sẽ CHỜ cả lượt tải hồ sơ từ máy chủ nếu chưa có cache, kéo theo gọi mạng
/// chỉ để lọc hàng đợi theo chủ — và trong test không override hồ sơ, treo luôn
/// `pumpAndSettle`. `.value` null khi chưa có phiên hoặc hồ sơ chưa tải xong, đúng
/// nghĩa "chưa biết ai đang dùng" — không có gì để tính vào hàng đợi lúc đó.
/// `unwrapPrevious`: sau `invalidate` (đổi tài khoản) Riverpod giữ hồ sơ CŨ suốt lúc tải/lỗi — đọc thẳng
/// `.value` sẽ gửi hàng đợi của người trước bằng JWT của người sau.
Future<String?> readCurrentUserId(Ref ref) async {
  try {
    return ref.read(userProfileNotifierProvider).unwrapPrevious().value?.id;
  } on Object {
    return null;
  }
}

/// Một thể hiện duy nhất: khóa tuần tự và tập "đang gửi" nằm trong nó.
final outboxStoreProvider = Provider<OutboxStore>((ref) => OutboxStore(ref.watch(localStoreProvider)));

/// Toàn cảnh hàng đợi của người đang đăng nhập — dải và màn trạng thái đồng bộ (spec G3-8, Mục 7.1–7.2).
/// Theo dõi id người dùng (không chỉ đọc một lần): hồ sơ tải xong hoặc đổi tài khoản thì dải và màn cập nhật theo.
/// Chỉ đụng tới hồ sơ khi đã đăng nhập — `OfflineShell` bọc cả màn đăng nhập, dựng hồ sơ lúc đó sẽ gọi `/users/me` thừa.
final outboxSnapshotProvider = StreamProvider.autoDispose<OutboxSnapshot>((ref) {
  final signedIn = ref.watch(authStatusProvider).value == AuthStatus.authenticated;
  final owner = signedIn ? ref.watch(userProfileNotifierProvider.select((p) => p.unwrapPrevious().value?.id)) : null;
  return ref.watch(outboxStoreProvider).watchSnapshot(() async => owner);
});

/// Một thao tác theo localId, tự cập nhật — màn xung đột.
final outboxOpProvider = StreamProvider.autoDispose.family<OutboxOp?, String>(
  (ref, localId) => ref.watch(outboxStoreProvider).watchOne(localId),
);

final groupsRepositoryProvider =Provider<GroupsRepository>((ref) => GroupsRepository(ref.watch(localStoreProvider)));

final groupFinanceRepositoryProvider = Provider<GroupFinanceRepository>(
  (ref) => GroupFinanceRepository(
    ref.watch(localStoreProvider),
    outbox: ref.watch(outboxStoreProvider),
    currentUserId: () => readCurrentUserId(ref),
  ),
);

final outboxApiProvider = Provider<OutboxApi>((ref) => OutboxApi(dio: ref.watch(dioProvider)));

/// Tăng mỗi khi hàng đợi gửi xong thay đổi của một nhóm lên máy chủ. Màn đọc thẳng API (Sổ nợ, nợ bạn bè) theo dõi để
/// tải lại: màn thêm khoản chi xếp khoản vào hàng đợi rồi đóng ngay, nên lúc đóng máy chủ có thể chưa có khoản đó.
final serverWriteTickProvider = NotifierProvider<ServerWriteTick, int>(ServerWriteTick.new);

class ServerWriteTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final outboxSenderProvider = Provider<OutboxSender>((ref) {
  final sender = OutboxSender(
    outbox: ref.watch(outboxStoreProvider),
    store: ref.watch(localStoreProvider),
    api: ref.watch(outboxApiProvider),
    currentUserId: () => readCurrentUserId(ref),
    serverReachable: () =>
        ref.read(deviceOnlineProvider) && ref.read(networkStatusProvider) != NetworkStatus.offline,
    onGroupSent: (groupId) {
      // Kéo `revision` mới và mọi thay đổi khác của nhóm vừa nhận khoản chi.
      ref.read(groupSyncEngineProvider).refresh(groupId);
      ref.read(serverWriteTickProvider.notifier).bump();
    },
  );
  ref.onDispose(sender.cancelRetry);
  return sender;
});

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
