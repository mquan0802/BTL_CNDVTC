import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/offline/cache/network_status.dart';
import '../domain/debt_reminder_models.dart';
import '../domain/recurring_models.dart';

/// Lịch định kỳ & nhắc nợ của nhóm. Luôn gọi server, không lưu cục bộ — mọi thao tác ở đây cần mạng.
class RecurringService {
  RecurringService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<List<RecurringRule>> listRules(String groupId) async {
    final response = await _dio.get<Map<String, dynamic>>('/groups/$groupId/recurring-rules');
    return (response.data!['data'] as List<dynamic>)
        .map((e) => RecurringRule.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<RecurringRule> createRule(String groupId, Map<String, dynamic> body) async {
    final response = await _dio.post<Map<String, dynamic>>('/groups/$groupId/recurring-rules', data: body);
    return RecurringRule.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<RecurringRule> updateRule(String ruleId, Map<String, dynamic> body) async {
    final response = await _dio.patch<Map<String, dynamic>>('/recurring-rules/$ruleId', data: body);
    return RecurringRule.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<void> pauseRule(String ruleId) async {
    await _dio.post<void>('/recurring-rules/$ruleId/pause');
  }

  Future<void> resumeRule(String ruleId) async {
    await _dio.post<void>('/recurring-rules/$ruleId/resume');
  }

  /// Ngừng hẳn — server bỏ qua luôn các kỳ đang chờ.
  Future<void> deleteRule(String ruleId) async {
    await _dio.delete<void>('/recurring-rules/$ruleId');
  }

  Future<List<RecurringRun>> listRuns(String ruleId) async {
    final response = await _dio.get<Map<String, dynamic>>('/recurring-rules/$ruleId/runs');
    return (response.data!['data'] as List<dynamic>)
        .map((e) => RecurringRun.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<PendingRecurringRun>> listPending() async {
    final response = await _dio.get<Map<String, dynamic>>('/recurring-rules/pending');
    return (response.data!['data'] as List<dynamic>)
        .map((e) => PendingRecurringRun.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> confirmRun(String runId, String amount) async {
    await _dio.post<void>('/recurring-runs/$runId/confirm', data: {'amount': amount});
  }

  Future<void> skipRun(String runId) async {
    await _dio.post<void>('/recurring-runs/$runId/skip');
  }

  /// Một trang người đang nợ mình trong nhóm.
  Future<DebtorPage> listDebtors(String groupId, {int page = 1, int limit = 20}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/groups/$groupId/debtors',
      queryParameters: {'page': page, 'limit': limit},
    );
    return DebtorPage.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  /// Nhắc những người đã chọn, hoặc tất cả (`all: true`) — máy chủ tự tính lại danh sách khi `all`.
  Future<RemindResult> remindDebtors(String groupId, {List<String>? memberIds, bool all = false}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/groups/$groupId/debt-reminders',
      data: all ? {'all': true} : {'debtorMemberIds': memberIds},
    );
    return RemindResult.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
}

final recurringServiceProvider = Provider<RecurringService>((ref) => RecurringService(dio: ref.watch(dioProvider)));

final recurringRulesProvider = FutureProvider.autoDispose.family<List<RecurringRule>, String>((ref, groupId) {
  ref.refetchOnReconnect();
  return ref.watch(recurringServiceProvider).listRules(groupId);
});

final recurringRunsProvider = FutureProvider.autoDispose.family<List<RecurringRun>, String>((ref, ruleId) {
  ref.refetchOnReconnect();
  return ref.watch(recurringServiceProvider).listRuns(ruleId);
});

/// Kỳ chờ mình nhập số tiền, của mọi nhóm — banner lọc theo nhóm bằng `pendingOfGroup`.
final pendingRecurringRunsProvider = FutureProvider.autoDispose<List<PendingRecurringRun>>((ref) {
  ref.refetchOnReconnect();
  return ref.watch(recurringServiceProvider).listPending();
});
