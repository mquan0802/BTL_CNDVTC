import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/offline/cache/network_status.dart';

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
        groups: (json['groups'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(HiddenGroupRef.fromJson)
            .toList(),
      );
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

  /// Tìm hoặc tạo nhóm ẩn cho mình và [friendIds]; trả groupId để mở màn thêm khoản chi.
  Future<String> openHiddenGroup(List<String> friendIds) async {
    final response = await _dio.post<Map<String, dynamic>>('/hidden-groups', data: {'memberUserIds': friendIds});
    return (response.data!['data'] as Map<String, dynamic>)['groupId'] as String;
  }
}

final debtBookServiceProvider = Provider<DebtBookService>((ref) => DebtBookService(dio: ref.watch(dioProvider)));

final friendDebtsProvider = FutureProvider.autoDispose<List<FriendDebt>>((ref) {
  ref.refetchOnReconnect();
  return ref.watch(debtBookServiceProvider).listDebts();
});
