import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

/// Phần chia của một thành viên trong một khoản chi.
class ExpenseShareSummary {
  const ExpenseShareSummary({required this.groupMemberId, required this.amount});

  final String groupMemberId;
  final String amount;

  factory ExpenseShareSummary.fromJson(Map<String, dynamic> json) {
    return ExpenseShareSummary(
      groupMemberId: json['groupMemberId'] as String,
      amount: json['amount'] as String,
    );
  }
}

/// Chỉ giữ đúng field cần cho danh sách khoản chi — không phải toàn bộ
/// `ExpenseResponseDto` phía backend (VD bỏ qua splitType, version, receiptUrl).
class ExpenseSummary {
  const ExpenseSummary({
    required this.id,
    required this.title,
    required this.amount,
    required this.paidByMemberId,
    required this.spentAt,
    required this.shares,
  });

  final String id;
  final String title;
  final String amount;
  final String paidByMemberId;
  final DateTime spentAt;
  final List<ExpenseShareSummary> shares;

  factory ExpenseSummary.fromJson(Map<String, dynamic> json) {
    return ExpenseSummary(
      id: json['id'] as String,
      title: json['title'] as String,
      amount: json['amount'] as String,
      paidByMemberId: json['paidByMemberId'] as String,
      spentAt: DateTime.parse(json['spentAt'] as String),
      shares: (json['shares'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(ExpenseShareSummary.fromJson)
          .toList(),
    );
  }
}

class ExpensePage {
  const ExpensePage({required this.items, required this.nextCursor});

  final List<ExpenseSummary> items;
  final String? nextCursor;

  factory ExpensePage.fromJson(Map<String, dynamic> json) {
    return ExpensePage(
      items: (json['items'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(ExpenseSummary.fromJson)
          .toList(),
      nextCursor: json['nextCursor'] as String?,
    );
  }
}

/// Gọi API khoản chi (`/groups/:id/expenses`).
class ExpensesService {
  ExpensesService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// [body] đã đúng shape `CreateExpenseDto` phía backend — dựng bằng
  /// `buildSplitPayload()` cho phần `split`, xem `domain/split_method.dart`.
  Future<void> createExpense(String groupId, Map<String, dynamic> body) async {
    await _dio.post<void>('/groups/$groupId/expenses', data: body);
  }

  /// Danh sách khoản chi của nhóm, phân trang con trỏ (`cursor`/`nextCursor`).
  Future<ExpensePage> listExpenses(String groupId, {String? cursor}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/groups/$groupId/expenses',
      queryParameters: {if (cursor != null) 'cursor': cursor},
    );
    return ExpensePage.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
}

final expensesServiceProvider = Provider<ExpensesService>((ref) {
  return ExpensesService(dio: ref.watch(dioProvider));
});
