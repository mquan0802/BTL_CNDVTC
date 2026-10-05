import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

class SettlementSuggestionItem {
  const SettlementSuggestionItem({required this.fromMemberId, required this.toMemberId, required this.amount});

  final String fromMemberId;
  final String toMemberId;
  final String amount;

  factory SettlementSuggestionItem.fromJson(Map<String, dynamic> json) => SettlementSuggestionItem(
        fromMemberId: json['fromMemberId'] as String,
        toMemberId: json['toMemberId'] as String,
        amount: json['amount'] as String,
      );
}

/// Các lệnh ghi thanh toán. Không lưu gì cục bộ; người gọi làm mới kho sau khi thành công.
class BalancesService {
  BalancesService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<List<SettlementSuggestionItem>> getSuggestions(String groupId) async {
    final response = await _dio.get<Map<String, dynamic>>('/groups/$groupId/settlements/suggestions');
    final list = (response.data!['data'] as Map<String, dynamic>)['suggestions'] as List<dynamic>;
    return list.map((e) => SettlementSuggestionItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> createManual(String groupId, {required String toMemberId, required String amount}) async {
    await _dio.post<void>('/groups/$groupId/settlements/manual', data: {'toMemberId': toMemberId, 'amount': amount});
  }

  Future<void> createRequest(String groupId, {required String toMemberId, required String amount}) async {
    await _dio.post<void>('/groups/$groupId/settlements/requests', data: {'toMemberId': toMemberId, 'amount': amount});
  }

  Future<void> markPaid(String settlementId) async {
    await _dio.post<void>('/settlements/$settlementId/mark-paid');
  }

  Future<void> confirm(String settlementId) async {
    await _dio.post<void>('/settlements/$settlementId/confirm');
  }

  Future<void> decline(String settlementId) async {
    await _dio.post<void>('/settlements/$settlementId/decline');
  }

  Future<void> cancel(String settlementId) async {
    await _dio.post<void>('/settlements/$settlementId/cancel');
  }
}

final balancesServiceProvider = Provider<BalancesService>((ref) => BalancesService(dio: ref.watch(dioProvider)));
