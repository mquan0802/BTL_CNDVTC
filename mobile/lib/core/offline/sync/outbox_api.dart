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
}
