import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../../../core/offline/queue/outbox_store.dart';
import '../../../core/offline/storage/local_store.dart';
import '../../groups/data/groups_service.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import 'debt_book_service.dart';

/// Thay đổi đang chờ của một khoản đã có trên máy chủ: sửa (có [replacement] là bản đã sửa), xóa hoặc xung đột.
class DebtBookChange {
  const DebtBookChange({required this.state, required this.op, this.replacement});

  final SyncState state;
  final OutboxOp op;
  final DebtBookExpense? replacement;
}

/// Phần hàng đợi trên máy của tab Chi riêng — để khoản vừa ghi/sửa/xóa hiện ngay như màn nhóm, trong khi danh sách
/// chính vẫn phân trang từ máy chủ.
class DebtBookQueue {
  const DebtBookQueue({this.creates = const [], this.changes = const {}});

  /// Khoản tạo mới chưa lên máy chủ (chờ gửi, đang gửi, xung đột hoặc gửi hỏng), mới nhất trước.
  final List<DebtBookExpense> creates;

  /// Theo id khoản trên máy chủ.
  final Map<String, DebtBookChange> changes;

  /// Phủ thay đổi đang chờ lên một dòng lấy từ máy chủ.
  DebtBookExpense apply(DebtBookExpense row) {
    final change = changes[row.id];
    if (change == null) return row;
    return (change.replacement ?? row).withSync(change.state, op: change.op, local: row.local);
  }
}

/// Đổi một khoản trong hàng đợi (bản xem trước lúc bấm Lưu) sang dòng hiển thị, theo danh sách thành viên đã lưu
/// trên máy của nhóm ẩn đó.
DebtBookExpense _toRow(CachedExpense expense, GroupDetail group, String myUserId) {
  final s = expense.summary;
  final me = group.members.where((m) => m.userId == myUserId).firstOrNull;
  String nameOf(String memberId) =>
      group.members.where((m) => m.id == memberId).map((m) => m.displayName).firstOrNull ?? 'Thành viên';
  final myShare = s.shares
      .where((share) => share.groupMemberId == me?.id)
      .fold(BigInt.zero, (sum, share) => sum + BigInt.parse(share.amount));
  return DebtBookExpense(
    id: s.id,
    groupId: group.id,
    spentAt: s.spentAt,
    title: s.title,
    amount: s.amount,
    payerName: nameOf(s.paidByMemberId),
    paidByMe: s.paidByMemberId == me?.id,
    otherMemberNames: [
      for (final m in group.members)
        if (m.userId != myUserId) m.displayName,
    ],
    myShare: myShare.toString(),
    status: s.status,
    syncState: expense.syncState,
    op: expense.op,
    local: expense,
  );
}

/// Hàm thuần: từ hàng đợi của người dùng và các nhóm ẩn đã lưu trên máy, dựng phần hàng đợi của tab Chi riêng.
/// Thao tác của nhóm không ẩn (hoặc nhóm chưa có trên máy) bị bỏ qua; thao tác người dùng đã bỏ ([OutboxOp.discard])
/// cũng vậy.
DebtBookQueue buildDebtBookQueue({
  required List<OutboxOp> pending,
  required List<OutboxOp> dead,
  required Map<String, GroupDetail> hiddenGroups,
  required String myUserId,
  required bool Function(String localId) isSending,
}) {
  final creates = <DebtBookExpense>[];
  final changes = <String, DebtBookChange>{};

  for (final op in pending) {
    final group = hiddenGroups[op.groupId];
    if (group == null || op.discard != null) continue;
    final state = op.conflict != null
        ? SyncState.conflict
        : op.op == OutboxOp.deleteExpense
            ? SyncState.pendingDelete
            : isSending(op.localId)
                ? SyncState.sending
                : SyncState.pending;
    if (op.op == OutboxOp.createExpense) {
      creates.add(_toRow(CachedExpense.fromJson(op.preview, syncState: state, op: op), group, myUserId));
    } else if (op.targetId != null) {
      final replacement = op.op == OutboxOp.updateExpense && op.conflict == null
          ? _toRow(CachedExpense.fromJson(op.preview, syncState: state, op: op), group, myUserId)
          : null;
      changes[op.targetId!] = DebtBookChange(state: state, op: op, replacement: replacement);
    }
  }
  for (final op in dead) {
    final group = hiddenGroups[op.groupId];
    if (group == null || op.op != OutboxOp.createExpense) continue;
    creates.add(_toRow(CachedExpense.fromJson(op.preview, syncState: SyncState.dead, op: op), group, myUserId));
  }
  creates.sort((a, b) => b.spentAt.compareTo(a.spentAt));
  return DebtBookQueue(creates: creates, changes: changes);
}

/// Theo dõi hàng đợi: mỗi lần hàng đợi đổi (lưu khoản, bắt đầu gửi, gửi xong, gửi hỏng) thì dựng lại.
final debtBookQueueProvider = StreamProvider.autoDispose<DebtBookQueue>((ref) {
  final owner = ref.watch(userProfileNotifierProvider.select((p) => p.value?.id));
  if (owner == null) return Stream.value(const DebtBookQueue());
  final outbox = ref.watch(outboxStoreProvider);
  final store = ref.watch(localStoreProvider);

  Future<DebtBookQueue> read() async {
    final pending = await outbox.pending(owner);
    final dead = await outbox.dead(owner);
    final hidden = <String, GroupDetail>{};
    for (final groupId in {
      for (final op in [...pending, ...dead]) op.groupId
    }) {
      final json = await store.get(Boxes.groups, Boxes.detailKey(groupId));
      if (json == null) continue;
      final group = GroupDetail.fromJson(json);
      if (group.isHidden) hidden[groupId] = group;
    }
    return buildDebtBookQueue(
      pending: pending,
      dead: dead,
      hiddenGroups: hidden,
      myUserId: owner,
      isSending: outbox.isSending,
    );
  }

  Stream<DebtBookQueue> watch() async* {
    yield await read();
    await for (final _ in outbox.watch()) {
      yield await read();
    }
  }

  return watch();
});
