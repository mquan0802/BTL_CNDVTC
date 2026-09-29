import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

/// Gọi API tạo khoản chi (`POST /groups/:id/expenses`).
class ExpensesService {
  ExpensesService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// [body] đã đúng shape `CreateExpenseDto` phía backend — dựng bằng
  /// `buildSplitPayload()` cho phần `split`, xem `domain/split_method.dart`.
  Future<void> createExpense(String groupId, Map<String, dynamic> body) async {
    await _dio.post<void>('/groups/$groupId/expenses', data: body);
  }
}

final expensesServiceProvider = Provider<ExpensesService>((ref) {
  return ExpensesService(dio: ref.watch(dioProvider));
});
