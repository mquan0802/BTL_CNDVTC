import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';

/// Link kết bạn của một tài khoản — tĩnh, dùng lại được, không hết hạn
/// (xem `FriendshipsService.getFriendLinkPreview` ở backend). Là link https tới
/// trang trung gian của backend (`AppLinksController`) để app chat nào cũng bấm
/// được; trang đó chuyển tiếp sang `splitmate://app/friend/<id>` mở app.
String friendShareLink(String userId) => '${AppConfig.apiBaseUrl}/l/friend/$userId';

class Friend {
  const Friend({required this.id, required this.displayName, required this.avatarUrl, this.friendDate});

  final String id;
  final String displayName;
  final String? avatarUrl;

  /// Ngày hai người thành bạn. Null khi lấy từ link xem trước (chưa là bạn).
  final DateTime? friendDate;

  factory Friend.fromJson(Map<String, dynamic> json) {
    final friendDate = json['friendDate'] as String?;
    return Friend(
      id: json['id'] as String,
      displayName: json['displayName'] as String,
      avatarUrl: json['avatarUrl'] as String?,
      friendDate: friendDate == null ? null : DateTime.parse(friendDate).toLocal(),
    );
  }
}

class SharedDebtGroup {
  const SharedDebtGroup({required this.id, required this.name, this.hidden = false});

  final String id;
  final String name;

  /// Nhóm ẩn = khoản ghi ở tab Sổ nợ.
  final bool hidden;

  factory SharedDebtGroup.fromJson(Map<String, dynamic> json) => SharedDebtGroup(
        id: json['id'] as String,
        name: json['name'] as String,
        hidden: json['kind'] == 'HIDDEN',
      );
}

/// "Gồm Sổ nợ + 2 nhóm" — nguồn nợ với một người bạn, gọi tên theo cách người dùng thấy.
String describeDebtSources(List<SharedDebtGroup> groups) {
  final hasBook = groups.any((g) => g.hidden);
  final normal = groups.where((g) => !g.hidden).length;
  final parts = [if (hasBook) 'Chi riêng', if (normal > 0) '$normal nhóm'];
  return parts.isEmpty ? '' : 'Gồm ${parts.join(' + ')}';
}

/// Một thanh toán đã hoàn tất của mình — màn Lịch sử thanh toán.
class FriendPayment {
  const FriendPayment({
    required this.id,
    required this.hidden,
    required this.groupName,
    required this.occurredAt,
    required this.amount,
    required this.paidByMe,
    required this.counterpartName,
  });

  final String id;
  final bool hidden;
  final String groupName;
  final DateTime occurredAt;
  final String amount;
  final bool paidByMe;
  final String counterpartName;

  /// "Chi riêng" thay cho tên nhóm ẩn.
  String get sourceLabel => hidden ? 'Chi riêng' : groupName;

  factory FriendPayment.fromJson(Map<String, dynamic> json) => FriendPayment(
        id: json['id'] as String,
        hidden: json['kind'] == 'HIDDEN',
        groupName: json['groupName'] as String,
        occurredAt: DateTime.parse(json['occurredAt'] as String).toLocal(),
        amount: json['amount'] as String,
        paidByMe: json['paidByMe'] as bool,
        counterpartName: json['counterpartName'] as String,
      );
}

class FriendPaymentPage {
  const FriendPaymentPage({required this.items, required this.nextCursor});

  final List<FriendPayment> items;
  final String? nextCursor;
}

/// Thanh toán đang mở giữa mình và người bạn trong một nguồn.
class OpenSettlement {
  const OpenSettlement({required this.id, required this.status, required this.amount, required this.payerIsMe});

  final String id;

  /// PENDING (đã mở QR, chưa báo chuyển) hoặc AWAITING_CONFIRMATION (đã báo chuyển, chờ người nhận).
  final String status;
  final String amount;
  final bool payerIsMe;

  bool get awaitingConfirmation => status == 'AWAITING_CONFIRMATION';

  factory OpenSettlement.fromJson(Map<String, dynamic> json) => OpenSettlement(
        id: json['id'] as String,
        status: json['status'] as String,
        amount: json['amount'] as String,
        payerIsMe: json['payerIsMe'] as bool,
      );
}

/// Một nơi có nợ giữa mình và người bạn: một khoản Sổ nợ hoặc một nhóm thường.
class FriendDebtSource {
  const FriendDebtSource({
    required this.groupId,
    required this.hidden,
    required this.name,
    required this.otherMemberNames,
    required this.myMemberId,
    required this.friendMemberId,
    required this.amount,
    this.openSettlement,
  });

  final String groupId;
  final bool hidden;
  final String name;
  final List<String> otherMemberNames;
  final String myMemberId;
  final String friendMemberId;

  /// Có dấu, khác 0. Dương: bạn nợ mình trong nguồn này.
  final String amount;
  final OpenSettlement? openSettlement;

  bool get friendOwesMe => BigInt.parse(amount) > BigInt.zero;
  String get absAmount => BigInt.parse(amount).abs().toString();

  /// Nhãn không lộ khái niệm "nhóm ẩn": "Sổ nợ", "Sổ nợ · cùng Y, Z" hoặc tên nhóm.
  String get label => !hidden
      ? name
      : otherMemberNames.isEmpty
          ? 'Chi riêng'
          : 'Chi riêng · cùng ${otherMemberNames.join(', ')}';

  factory FriendDebtSource.fromJson(Map<String, dynamic> json) {
    final open = json['openSettlement'];
    return FriendDebtSource(
      groupId: json['groupId'] as String,
      hidden: json['kind'] == 'HIDDEN',
      name: json['name'] as String,
      otherMemberNames: (json['otherMemberNames'] as List<dynamic>).cast<String>(),
      myMemberId: json['myMemberId'] as String,
      friendMemberId: json['friendMemberId'] as String,
      amount: json['amount'] as String,
      openSettlement: open is Map<String, dynamic> ? OpenSettlement.fromJson(open) : null,
    );
  }
}

/// Màn "Nợ với X": tổng ròng và từng nguồn.
class FriendDebtDetail {
  const FriendDebtDetail({
    required this.friendId,
    required this.displayName,
    required this.avatarUrl,
    required this.netAmount,
    required this.remindedToday,
    required this.sources,
  });

  final String friendId;
  final String displayName;
  final String? avatarUrl;

  /// Dương: bạn nợ mình; âm: mình nợ bạn; "0": cân bằng.
  final String netAmount;
  final bool remindedToday;
  final List<FriendDebtSource> sources;

  int get sign => BigInt.parse(netAmount).sign;

  factory FriendDebtDetail.fromJson(Map<String, dynamic> json) => FriendDebtDetail(
        friendId: json['friendId'] as String,
        displayName: json['displayName'] as String,
        avatarUrl: json['avatarUrl'] as String?,
        netAmount: json['netAmount'] as String,
        remindedToday: json['remindedToday'] as bool? ?? false,
        sources: (json['sources'] as List<dynamic>)
            .map((e) => FriendDebtSource.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class FriendDebtSummary {
  const FriendDebtSummary({
    required this.friendId,
    required this.netAmount,
    required this.sharedGroups,
    this.remindedToday = false,
    this.awaitingMyConfirmation = 0,
  });

  final String friendId;

  /// Dương: bạn nợ mình; âm: mình nợ bạn. Giữ nguyên chuỗi để tránh mất độ chính xác.
  final String netAmount;
  final List<SharedDebtGroup> sharedGroups;

  /// Mình đã nhắc người này hôm nay (máy chủ giới hạn 1 lần/ngày) — mở lại màn vẫn nhớ.
  final bool remindedToday;

  /// Số thanh toán người này đã báo chuyển, đang chờ mình xác nhận.
  final int awaitingMyConfirmation;

  bool get friendOwesMe => BigInt.parse(netAmount) > BigInt.zero;

  factory FriendDebtSummary.fromJson(Map<String, dynamic> json) => FriendDebtSummary(
        friendId: json['friendId'] as String,
        netAmount: json['netAmount'] as String,
        sharedGroups: (json['sharedGroups'] as List<dynamic>)
            .map((group) => SharedDebtGroup.fromJson(group as Map<String, dynamic>))
            .toList(),
        remindedToday: json['remindedToday'] as bool? ?? false,
        awaitingMyConfirmation: json['awaitingMyConfirmation'] as int? ?? 0,
      );
}

/// Gọi API bạn bè (`/friends`).
class FriendsService {
  FriendsService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// Danh sách bạn đã kết của người dùng hiện tại.
  Future<List<Friend>> getFriends() async {
    final response = await _dio.get<Map<String, dynamic>>('/friends');
    final payload = response.data ?? const <String, dynamic>{};
    final data = payload['data'];
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(Friend.fromJson).toList();
  }

  /// Tổng nợ trực tiếp với bạn bè; đọc tiếp mọi trang vì màn bạn bè cần ghép số dư theo từng người.
  Future<Map<String, FriendDebtSummary>> getDebtSummaries() async {
    final summaries = <String, FriendDebtSummary>{};
    final seenCursors = <String>{};
    String? cursor;

    do {
      final response = await _dio.get<Map<String, dynamic>>(
        '/friends/debt-summary',
        queryParameters: {'limit': 100, if (cursor != null) 'cursor': cursor},
      );
      final page = response.data?['data'];
      if (page is! Map<String, dynamic> || page['items'] is! List) {
        throw const FormatException('Phản hồi tổng nợ bạn bè không hợp lệ');
      }

      for (final item in page['items'] as List<dynamic>) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Một dòng tổng nợ bạn bè không hợp lệ');
        }
        final summary = FriendDebtSummary.fromJson(item);
        summaries[summary.friendId] = summary;
      }

      final nextCursor = page['nextCursor'];
      if (nextCursor != null && nextCursor is! String) {
        throw const FormatException('Cursor tổng nợ bạn bè không hợp lệ');
      }
      cursor = nextCursor as String?;
      if (cursor != null && !seenCursors.add(cursor)) {
        throw const FormatException('Cursor tổng nợ bạn bè bị lặp');
      }
    } while (cursor != null);

    return summaries;
  }

  Future<FriendPaymentPage> listPayments({String? cursor, int limit = 20}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/friends/payments',
      queryParameters: {'limit': limit, if (cursor != null) 'cursor': cursor},
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    return FriendPaymentPage(
      items: (data['items'] as List<dynamic>).whereType<Map<String, dynamic>>().map(FriendPayment.fromJson).toList(),
      nextCursor: data['nextCursor'] as String?,
    );
  }

  Future<FriendDebtDetail> getDebtDetail(String friendId) async {
    final response = await _dio.get<Map<String, dynamic>>('/friends/$friendId/debt');
    return FriendDebtDetail.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<void> remindDebt(String friendId) => _dio.post<void>('/friends/$friendId/remind-debt');

  /// Xem trước tài khoản từ link kết bạn, trước khi gửi lời mời.
  Future<Friend> previewFriendLink(String userId) async {
    final response = await _dio.get<Map<String, dynamic>>('/friends/link/$userId');
    return Friend.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<void> sendFriendRequest(String receiverId) {
    return _dio.post<void>('/friends/requests', data: {'receiverId': receiverId});
  }

  /// Lời mời kết bạn người khác gửi tới mình, đang chờ trả lời (mới nhất trước).
  Future<List<FriendRequest>> getIncomingRequests() async {
    final response = await _dio.get<Map<String, dynamic>>('/friends/requests');
    final data = response.data?['data'];
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        // Người gửi đã bị xoá thì server trả sender null — bỏ qua, không làm vỡ cả danh sách.
        .where((json) => json['sender'] is Map<String, dynamic>)
        .map(FriendRequest.fromJson)
        .toList();
  }

  Future<void> acceptRequest(String requestId) => _dio.post<void>('/friends/requests/$requestId/accept');

  Future<void> declineRequest(String requestId) => _dio.post<void>('/friends/requests/$requestId/decline');
}

class FriendRequest {
  const FriendRequest({required this.id, required this.sender});

  final String id;
  final Friend sender;

  factory FriendRequest.fromJson(Map<String, dynamic> json) => FriendRequest(
        id: json['id'] as String,
        sender: Friend.fromJson(json['sender'] as Map<String, dynamic>),
      );
}

/// Lời mời kết bạn đang chờ mình trả lời — phần đầu tab Bạn bè.
final friendRequestsProvider = FutureProvider.autoDispose<List<FriendRequest>>((ref) {
  ref.refetchOnReconnect();
  return ref.watch(friendsServiceProvider).getIncomingRequests();
});

final friendDebtSummariesProvider = FutureProvider.autoDispose<Map<String, FriendDebtSummary>>((ref) {
  ref.refetchOnReconnect();
  ref.watch(serverWriteTickProvider);
  return ref.watch(friendsServiceProvider).getDebtSummaries();
});

final friendDebtDetailProvider = FutureProvider.autoDispose.family<FriendDebtDetail, String>((ref, friendId) {
  ref.refetchOnReconnect();
  ref.watch(serverWriteTickProvider);
  return ref.watch(friendsServiceProvider).getDebtDetail(friendId);
});

final friendsServiceProvider = Provider<FriendsService>((ref) {
  return FriendsService(dio: ref.watch(dioProvider));
});

/// Số lượng bạn bè — dùng cho card chia sẻ hồ sơ ở màn Profile.
final friendsCountProvider = FutureProvider<int>((ref) async {
  ref.refetchOnReconnect();
  // Provider sống suốt app: phải đếm lại khi đổi tài khoản (đăng nhập làm mới authStatusProvider),
  // nếu không tài khoản mới thấy số bạn của tài khoản cũ.
  // Chỉ phụ thuộc để được làm mới, không chờ giá trị: đọc phiên lỗi cũng không được làm hỏng số đếm.
  ref.watch(authStatusProvider);
  final friends = await ref.watch(friendsServiceProvider).getFriends();
  return friends.length;
});
