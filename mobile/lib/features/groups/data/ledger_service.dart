import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.groupId,
    required this.actorUserId,
    required this.action,
    required this.targetType,
    required this.targetId,
    required this.beforeData,
    required this.afterData,
    required this.createdAt,
  });

  final String id;
  final String groupId;
  final String actorUserId;
  final String action;
  final String targetType;
  final String targetId;
  final Map<String, dynamic>? beforeData;
  final Map<String, dynamic>? afterData;
  final DateTime createdAt;

  factory LedgerEntry.fromJson(Map<String, dynamic> json) {
    return LedgerEntry(
      id: json['id'] as String,
      groupId: json['groupId'] as String,
      actorUserId: json['actorUserId'] as String,
      action: json['action'] as String,
      targetType: json['targetType'] as String,
      targetId: json['targetId'] as String,
      beforeData: json['beforeData'] as Map<String, dynamic>?,
      afterData: json['afterData'] as Map<String, dynamic>?,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'groupId': groupId,
        'actorUserId': actorUserId,
        'action': action,
        'targetType': targetType,
        'targetId': targetId,
        'beforeData': beforeData,
        'afterData': afterData,
        'createdAt': createdAt.toIso8601String(),
      };
}

class LedgerPage {
  const LedgerPage({required this.items, required this.total, required this.limit, required this.offset});

  final List<LedgerEntry> items;
  final int total;
  final int limit;
  final int offset;

  factory LedgerPage.fromJson(Map<String, dynamic> json) {
    return LedgerPage(
      items: (json['items'] as List<dynamic>).whereType<Map<String, dynamic>>().map(LedgerEntry.fromJson).toList(),
      total: json['total'] as int,
      limit: json['limit'] as int,
      offset: json['offset'] as int,
    );
  }

  Map<String, dynamic> toJson() => {
        'items': [for (final e in items) e.toJson()],
        'total': total,
        'limit': limit,
        'offset': offset,
      };
}

class LedgerService {
  LedgerService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<LedgerPage> getLedger(String groupId, {int limit = 20, int offset = 0}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/groups/$groupId/ledger',
      queryParameters: {'limit': limit, 'offset': offset},
    );
    return LedgerPage.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
}

final ledgerServiceProvider = Provider<LedgerService>((ref) {
  return LedgerService(dio: ref.watch(dioProvider));
});
