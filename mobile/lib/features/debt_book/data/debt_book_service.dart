import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/offline/cache/expense_filter.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../../../core/offline/queue/outbox_store.dart';
import '../../friends/data/friends_service.dart';

/// Một nhóm ẩn (sổ nợ riêng với một tập bạn) — mở bằng màn chi tiết nhóm sẵn có.
class HiddenGroupRef {
  const HiddenGroupRef({required this.id, required this.name, required this.memberCount});

  final String id;
  final String name;
  final int memberCount;

  factory HiddenGroupRef.fromJson(Map<String, dynamic> json) => HiddenGroupRef(
        id: json['id'] as String,
        name: json['name'] as String,
        memberCount: json['memberCount'] as int,
      );
}

/// Số nợ ròng với một người bạn, gộp qua mọi nhóm ẩn có cả hai người.
class FriendDebt {
  const FriendDebt({
    required this.friendId,
    required this.displayName,
    required this.avatarUrl,
    required this.netAmount,
    required this.groups,
  });

  final String friendId;
  final String displayName;
  final String? avatarUrl;

  /// MoneyString có dấu. Dương: bạn nợ mình; âm: mình nợ bạn; '0': cân bằng. Giữ chuỗi để không mất chữ số.
  final String netAmount;
  final List<HiddenGroupRef> groups;

  int get sign => BigInt.parse(netAmount).sign;

  factory FriendDebt.fromJson(Map<String, dynamic> json) => FriendDebt(
        friendId: json['friendId'] as String,
        displayName: json['displayName'] as String,
        avatarUrl: json['avatarUrl'] as String?,
        netAmount: json['netAmount'] as String,
        groups:
            (json['groups'] as List<dynamic>).whereType<Map<String, dynamic>>().map(HiddenGroupRef.fromJson).toList(),
      );
}

/// Một khoản chi ở tab Chi riêng.
class DebtBookExpense {
  const DebtBookExpense({
    required this.id,
    required this.groupId,
    required this.spentAt,
    required this.title,
    required this.amount,
    required this.payerName,
    required this.paidByMe,
    required this.otherMemberNames,
    required this.myShare,
    this.status = 'ACTIVE',
    this.syncState = SyncState.synced,
    this.op,
    this.local,
  });

  final String id;
  final String groupId;
  final DateTime spentAt;
  final String title;
  final String amount;
  final String payerName;
  final bool paidByMe;

  /// Thành viên trừ mình.
  final List<String> otherMemberNames;

  /// Phần chia của mình ("0" nếu không chịu).
  final String myShare;

  /// 'ACTIVE' | 'LOCKED' | 'PENDING_APPROVAL' | 'REJECTED' — hai giá trị sau chưa tính vào số nợ.
  final String status;

  /// Trạng thái với hàng đợi trên máy: `synced` = bản của máy chủ (hoặc vừa gửi xong, chờ trang mới).
  final SyncState syncState;

  /// Thao tác đang chờ của khoản này (nếu có) — để mở đúng sheet "đang chờ" / màn xung đột như màn nhóm.
  final OutboxOp? op;

  /// Bản trong hàng đợi (khoản tạo mới chưa lên máy chủ) — cho sheet khoản đang chờ.
  final CachedExpense? local;

  DebtBookExpense withSync(SyncState state, {OutboxOp? op, CachedExpense? local}) => DebtBookExpense(
        id: id,
        groupId: groupId,
        spentAt: spentAt,
        title: title,
        amount: amount,
        payerName: payerName,
        paidByMe: paidByMe,
        otherMemberNames: otherMemberNames,
        myShare: myShare,
        status: status,
        syncState: state,
        op: op,
        local: local,
      );

  factory DebtBookExpense.fromJson(Map<String, dynamic> json) => DebtBookExpense(
        id: json['id'] as String,
        groupId: json['groupId'] as String,
        spentAt: DateTime.parse(json['spentAt'] as String).toLocal(),
        title: json['title'] as String,
        amount: json['amount'] as String,
        payerName: json['payerName'] as String,
        paidByMe: json['paidByMe'] as bool,
        otherMemberNames: (json['otherMemberNames'] as List<dynamic>).cast<String>(),
        myShare: json['myShare'] as String,
        status: json['status'] as String? ?? 'ACTIVE',
      );
}

class DebtBookExpensePage {
  const DebtBookExpensePage({required this.items, required this.nextCursor});

  final List<DebtBookExpense> items;
  final String? nextCursor;
}

/// Ai trả khoản chi — bộ lọc "Ai trả" ở tab Chi riêng.
enum DebtBookPayer { all, me, others }

/// Bộ lọc danh sách khoản Chi riêng: từ khóa tên khoản [q], ai trả, và khoảng ngày chi [from, to). [periodLabel] là
/// chữ mô tả khoảng thời gian (null = không lọc thời gian). So sánh theo giá trị để làm khóa provider.
class DebtBookFilter {
  const DebtBookFilter({this.q = '', this.payer = DebtBookPayer.all, this.from, this.to, this.periodLabel});

  final String q;
  final DebtBookPayer payer;
  final DateTime? from;
  final DateTime? to;
  final String? periodLabel;

  /// Có điều kiện ở bảng lọc (ai trả / thời gian) — không tính ô tìm kiếm.
  bool get hasConditions => payer != DebtBookPayer.all || from != null || to != null;

  bool get isEmpty => q.trim().isEmpty && !hasConditions;

  /// Lọc trên máy cho khoản trong hàng đợi — cùng điều kiện máy chủ áp cho danh sách chính.
  bool matches(DebtBookExpense e) {
    final query = foldVietnamese(q.trim());
    if (query.isNotEmpty && !foldVietnamese(e.title).contains(query)) return false;
    if (payer == DebtBookPayer.me && !e.paidByMe) return false;
    if (payer == DebtBookPayer.others && e.paidByMe) return false;
    if (from != null && e.spentAt.isBefore(from!)) return false;
    if (to != null && !e.spentAt.isBefore(to!)) return false;
    return true;
  }

  DebtBookFilter withQuery(String value) =>
      DebtBookFilter(q: value, payer: payer, from: from, to: to, periodLabel: periodLabel);

  /// Giữ từ khóa, thay toàn bộ điều kiện của bảng lọc.
  DebtBookFilter withConditions(DebtBookFilter conditions) => DebtBookFilter(
        q: q,
        payer: conditions.payer,
        from: conditions.from,
        to: conditions.to,
        periodLabel: conditions.periodLabel,
      );

  @override
  bool operator ==(Object other) =>
      other is DebtBookFilter && other.q == q && other.payer == payer && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(q, payer, from, to);
}

class DebtBookService {
  DebtBookService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<List<FriendDebt>> listDebts() async {
    final response = await _dio.get<Map<String, dynamic>>('/hidden-groups/debts');
    final data = response.data!['data'];
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(FriendDebt.fromJson).toList();
  }

  Future<DebtBookExpensePage> listExpenses({
    String? cursor,
    int limit = 20,
    DebtBookFilter filter = const DebtBookFilter(),
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/hidden-groups/expenses',
      queryParameters: {
        'limit': limit,
        if (cursor != null) 'cursor': cursor,
        if (filter.q.trim().isNotEmpty) 'q': filter.q.trim(),
        if (filter.payer != DebtBookPayer.all) 'paidBy': filter.payer == DebtBookPayer.me ? 'me' : 'others',
        // Gửi mốc UTC: giờ địa phương của máy (đầu ngày/đầu tháng) đổi đúng sang một thời điểm cho máy chủ.
        if (filter.from != null) 'from': filter.from!.toUtc().toIso8601String(),
        if (filter.to != null) 'to': filter.to!.toUtc().toIso8601String(),
      },
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    return DebtBookExpensePage(
      items: (data['items'] as List<dynamic>).whereType<Map<String, dynamic>>().map(DebtBookExpense.fromJson).toList(),
      nextCursor: data['nextCursor'] as String?,
    );
  }

  /// Tìm hoặc tạo nhóm ẩn cho mình và [friendIds]; trả groupId để mở màn thêm khoản chi.
  Future<String> openHiddenGroup(List<String> friendIds) async {
    final response = await _dio.post<Map<String, dynamic>>('/hidden-groups', data: {'memberUserIds': friendIds});
    return (response.data!['data'] as Map<String, dynamic>)['groupId'] as String;
  }
}

final debtBookServiceProvider = Provider<DebtBookService>((ref) => DebtBookService(dio: ref.watch(dioProvider)));

final friendDebtsProvider = FutureProvider.autoDispose<List<FriendDebt>>((ref) {
  ref.refetchOnReconnect();
  ref.watch(serverWriteTickProvider);
  return ref.watch(debtBookServiceProvider).listDebts();
});

/// Trang đầu danh sách khoản Chi riêng; màn tự nối các trang sau.
final debtBookExpensesProvider = FutureProvider.autoDispose.family<DebtBookExpensePage, DebtBookFilter>((ref, filter) {
  ref.refetchOnReconnect();
  ref.watch(serverWriteTickProvider);
  return ref.watch(debtBookServiceProvider).listExpenses(filter: filter);
});

/// Sau khi ghi khoản hoặc trả tiền: làm mới mọi màn đọc số nợ — tab Bạn bè, tab Sổ nợ, màn "Nợ với X" — để
/// trả ở tab này thì tab kia cũng thấy (spec 2026-11-19-ban-be-so-no-design.md, Mục 3.4).
void refreshDebtViews(WidgetRef ref) {
  ref.invalidate(friendDebtSummariesProvider);
  ref.invalidate(friendDebtsProvider);
  ref.invalidate(debtBookExpensesProvider);
  ref.invalidate(friendDebtDetailProvider);
}
