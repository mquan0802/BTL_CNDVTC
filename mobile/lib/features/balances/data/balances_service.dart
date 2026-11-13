import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../domain/payable.dart';
import '../domain/settlement_detail.dart';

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

  /// "Bạn cần trả" (spec 2026-11-14): người mình đang nợ trên mọi nhóm, phân trang ở máy chủ.
  Future<PayablePage> listMyPayables({int page = 1, int limit = 20}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/users/me/payables',
      queryParameters: {'page': page, 'limit': limit},
    );
    return PayablePage.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<void> createManual(String groupId, {required String toMemberId, required String amount}) async {
    await _dio.post<void>('/groups/$groupId/settlements/manual', data: {'toMemberId': toMemberId, 'amount': amount});
  }

  /*
  [TẠM ĐÓNG createRequest - ĐÒI NỢ CÁ NHÂN]:
  Tính năng tạo yêu cầu thanh toán (đòi nợ riêng) tạm thời được đóng để tránh xung đột
  với các thanh toán đề xuất cân bằng nợ nhóm.
  Trong tương lai, chức năng này sẽ được chuyển sang module PersonalDebts riêng biệt.
  Future<void> createRequest(String groupId, {required String toMemberId, required String amount}) async {
    await _dio.post<void>('/groups/$groupId/settlements/requests', data: {'toMemberId': toMemberId, 'amount': amount});
  }
  */

  /// Người trả tự khởi tạo để thanh toán qua QR ngay (gợi ý của hệ thống).
  Future<SettlementDetail> createSelfPay(String groupId, {required String toMemberId, required String amount}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/groups/$groupId/settlements/pay',
      data: {'toMemberId': toMemberId, 'amount': amount},
    );
    return SettlementDetail.fromJson(response.data!['data'] as Map<String, dynamic>);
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

  Future<SettlementDetail> getSettlement(String settlementId) async {
    final response = await _dio.get<Map<String, dynamic>>('/settlements/$settlementId');
    return SettlementDetail.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  /// Số sự kiện ngân hàng mang mã của thanh toán này về sau khi nó đã kết thúc (spec cổng lắng nghe
  /// Mục 6.2) — hệ thống không tự đổi trạng thái, chỉ để hai bên nhìn thấy.
  Future<int> getBankWarnings(String settlementId) async {
    final response = await _dio.get<Map<String, dynamic>>('/settlements/$settlementId/bank-warnings');
    return (response.data!['data'] as Map<String, dynamic>)['count'] as int;
  }

  /// Idempotent phía server: gọi lại trên cùng một thanh toán trả về đúng mã đã tạo.
  /// `refresh: true` thu hồi mã đang hiệu lực và sinh mã khác (nút "Tạo mã mới").
  Future<PaymentIntent> createPaymentIntent(String settlementId, {bool refresh = false}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/settlements/$settlementId/payment-intent',
      queryParameters: refresh ? {'refresh': 'true'} : null,
    );
    return PaymentIntent.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
}

final balancesServiceProvider = Provider<BalancesService>((ref) => BalancesService(dio: ref.watch(dioProvider)));
