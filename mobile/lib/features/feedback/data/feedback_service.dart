import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../domain/feedback.dart';

/// Gọi API phản hồi (spec 2026-11-08-feedback-design, Mục 4.2). Phản hồi của backend bọc trong `{ data: ... }`.
class FeedbackService {
  FeedbackService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// Lời nhắn rỗng thì không gửi (backend cũng đổi rỗng thành null).
  Future<void> submit({required int rating, required List<String> tags, String? message}) async {
    final text = message?.trim() ?? '';
    await _dio.post<void>('/feedback', data: {
      'rating': rating,
      'tags': tags,
      if (text.isNotEmpty) 'message': text,
    });
  }

  /// Chỉ admin gọi được (403 với người khác).
  Future<FeedbackPage> list({int? rating, String? tag, String? cursor, int limit = 20}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/admin/feedback',
      queryParameters: {
        'limit': limit,
        if (rating != null) 'rating': rating,
        if (tag != null) 'tag': tag,
        if (cursor != null) 'cursor': cursor,
      },
    );
    return FeedbackPage.fromJson(response.data?['data'] as Map<String, dynamic>? ?? const {});
  }
}

final feedbackServiceProvider = Provider<FeedbackService>((ref) {
  return FeedbackService(dio: ref.watch(dioProvider));
});
