import 'package:dio/dio.dart';

/// Gọi máy chủ cho bộ gửi hàng đợi. Trả nguyên `data` để ghi đủ trường vào kho.
class OutboxApi {
  OutboxApi({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<Map<String, dynamic>> createExpense(String groupId, Map<String, dynamic> body,
      {required String idempotencyKey}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/groups/$groupId/expenses',
      data: body,
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return response.data!['data'] as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateExpense(String expenseId, Map<String, dynamic> body,
      {required String idempotencyKey}) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/expenses/$expenseId',
      data: body,
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return response.data!['data'] as Map<String, dynamic>;
  }

  Future<void> deleteExpense(String expenseId, {required String idempotencyKey}) =>
      _dio.delete<dynamic>('/expenses/$expenseId', options: Options(headers: {'Idempotency-Key': idempotencyKey}));

  Future<Map<String, dynamic>> getExpense(String expenseId) async {
    final response = await _dio.get<Map<String, dynamic>>('/expenses/$expenseId');
    return response.data!['data'] as Map<String, dynamic>;
  }

  /// Ghi nhật ký một thay đổi ngoại tuyến bị loại (spec G3-8, Mục 3.3).
  Future<void> discardOfflineChange(String expenseId, Map<String, dynamic> payload,
          {required String idempotencyKey}) =>
      _dio.post<dynamic>(
        '/expenses/$expenseId/offline-discards',
        data: payload,
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
}
