import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../../expenses/data/expenses_service.dart';

/// Điều kiện lọc gửi lên `GET /groups/:id/expenses/search` (Mục 7.11).
///
/// Không có trường category: backend đã hỗ trợ `categories=`, nhưng chưa có
/// API nào liệt kê danh mục của nhóm để UI cho người dùng chọn — bỏ qua tới
/// khi màn quản lý danh mục được xây, không phải thiếu sót của gói này.
class ExpenseSearchFilter {
  const ExpenseSearchFilter({
    this.from,
    this.to,
    this.paidByMemberIds = const [],
    this.sharedByMemberIds = const [],
    this.statuses,
    this.q,
  });

  final DateTime? from;
  final DateTime? to;
  final List<String> paidByMemberIds;
  final List<String> sharedByMemberIds;

  /// null = không lọc trạng thái (server trả cả ACTIVE + LOCKED, mặc định).
  final Set<String>? statuses;
  final String? q;

  /// Không có điều kiện lọc/tìm nào đang áp — dùng để phân biệt "nhóm chưa có
  /// khoản chi nào" với "không tìm thấy khoản chi nào khớp" khi kết quả rỗng.
  bool get isEmpty =>
      from == null &&
      to == null &&
      paidByMemberIds.isEmpty &&
      sharedByMemberIds.isEmpty &&
      (statuses == null || statuses!.isEmpty) &&
      (q == null || q!.isEmpty);

  /// [to] là ngày chọn (giờ 00:00) nhưng nghĩa là "hết ngày đó" — mốc 00:00 ngày kế tiếp (loại trừ).
  DateTime? get toExclusive => to == null ? null : DateTime(to!.year, to!.month, to!.day + 1);

  Map<String, dynamic> toQueryParameters() {
    return {
      // Gửi kèm múi giờ (UTC) — chuỗi local không offset bị server hiểu theo giờ server.
      if (from != null) 'from': from!.toUtc().toIso8601String(),
      // Server so `spentAt <= to`, nên gửi mốc cuối cùng của ngày.
      if (to != null) 'to': toExclusive!.subtract(const Duration(milliseconds: 1)).toUtc().toIso8601String(),
      if (paidByMemberIds.isNotEmpty) 'paidByMemberIds': paidByMemberIds.join(','),
      if (sharedByMemberIds.isNotEmpty) 'sharedByMemberIds': sharedByMemberIds.join(','),
      if (statuses != null && statuses!.isNotEmpty) 'statuses': statuses!.join(','),
      if (q != null && q!.isNotEmpty) 'q': q,
    };
  }
}

class ExpenseSearchResult {
  const ExpenseSearchResult({
    required this.items,
    required this.nextCursor,
    required this.totalAmount,
    required this.totalCount,
  });

  final List<ExpenseSummary> items;
  final String? nextCursor;

  /// MoneyString của TOÀN BỘ tập kết quả đang lọc — luôn hiển thị nguyên văn
  /// giá trị này, không tự cộng lại các `items` ở client (Mục 7.11).
  final String totalAmount;
  final int totalCount;

  factory ExpenseSearchResult.fromJson(Map<String, dynamic> json) {
    return ExpenseSearchResult(
      items: (json['items'] as List<dynamic>).whereType<Map<String, dynamic>>().map(ExpenseSummary.fromJson).toList(),
      nextCursor: json['nextCursor'] as String?,
      totalAmount: json['totalAmount'] as String,
      totalCount: json['totalCount'] as int,
    );
  }
}

/// Gọi API tìm kiếm và lọc khoản chi (`/groups/:id/expenses/search`).
class ExpenseSearchService {
  ExpenseSearchService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<ExpenseSearchResult> search(
    String groupId,
    ExpenseSearchFilter filter, {
    int limit = 20,
    String? cursor,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/groups/$groupId/expenses/search',
      queryParameters: {...filter.toQueryParameters(), 'limit': limit, if (cursor != null) 'cursor': cursor},
    );
    return ExpenseSearchResult.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
}

final expenseSearchServiceProvider = Provider<ExpenseSearchService>((ref) {
  return ExpenseSearchService(dio: ref.watch(dioProvider));
});
