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

/// Một người cần đồng thuận khoản chi (spec đồng thuận khoản chi, ĐT-01).
class ExpenseApproval {
  const ExpenseApproval({required this.memberId, required this.decision, this.reason});

  final String memberId;

  /// 'PENDING' | 'APPROVED' | 'REJECTED'.
  final String decision;

  /// Lý do không đồng thuận.
  final String? reason;

  factory ExpenseApproval.fromJson(Map<String, dynamic> json) => ExpenseApproval(
        memberId: json['memberId'] as String,
        decision: json['decision'] as String,
        reason: json['reason'] as String?,
      );
}

/// Chỉ giữ đúng field cần cho danh sách khoản chi — không phải toàn bộ
/// `ExpenseResponseDto` phía backend (VD bỏ qua splitType, version, receiptUrl,
/// description — những field đó chỉ cần khi mở màn sửa, xem `ExpenseDetail`).
class ExpenseSummary {
  const ExpenseSummary({
    required this.id,
    required this.title,
    required this.amount,
    required this.paidByMemberId,
    required this.createdByUserId,
    required this.spentAt,
    required this.status,
    required this.shares,
    this.approvals = const [],
  });

  final String id;
  final String title;
  final String amount;
  final String paidByMemberId;
  final String createdByUserId;
  final DateTime spentAt;

  /// 'ACTIVE' | 'LOCKED' | 'PENDING_APPROVAL' | 'REJECTED' — danh sách không bao giờ trả về 'DELETED'.
  final String status;
  final List<ExpenseShareSummary> shares;

  /// Người cần đồng thuận; rỗng với khoản tạo trước khi có tính năng đồng thuận.
  final List<ExpenseApproval> approvals;

  factory ExpenseSummary.fromJson(Map<String, dynamic> json) {
    return ExpenseSummary(
      id: json['id'] as String,
      title: json['title'] as String,
      amount: json['amount'] as String,
      paidByMemberId: json['paidByMemberId'] as String,
      createdByUserId: json['createdByUserId'] as String,
      spentAt: DateTime.parse(json['spentAt'] as String),
      status: json['status'] as String,
      shares: (json['shares'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(ExpenseShareSummary.fromJson)
          .toList(),
      approvals: (json['approvals'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ExpenseApproval.fromJson)
          .toList(),
    );
  }
}

/// Đầy đủ field cần để điền sẵn màn sửa khoản chi.
class ExpenseDetail {
  const ExpenseDetail({
    required this.id,
    required this.groupId,
    required this.title,
    required this.description,
    required this.amount,
    required this.paidByMemberId,
    required this.spentAt,
    required this.receiptUrl,
    required this.status,
    required this.splitType,
    required this.version,
    required this.shares,
  });

  final String id;
  final String groupId;
  final String title;
  final String? description;
  final String amount;
  final String paidByMemberId;
  final DateTime spentAt;
  final String? receiptUrl;
  final String status;

  /// 'EQUAL' | 'EXACT' | 'PERCENTAGE' | 'SHARE'.
  final String splitType;
  final int version;
  final List<ExpenseShareSummary> shares;

  factory ExpenseDetail.fromJson(Map<String, dynamic> json) {
    return ExpenseDetail(
      id: json['id'] as String,
      groupId: json['groupId'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      amount: json['amount'] as String,
      paidByMemberId: json['paidByMemberId'] as String,
      spentAt: DateTime.parse(json['spentAt'] as String),
      receiptUrl: json['receiptUrl'] as String?,
      status: json['status'] as String,
      splitType: json['splitType'] as String,
      version: json['version'] as int,
      shares: (json['shares'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(ExpenseShareSummary.fromJson)
          .toList(),
    );
  }
}

/// Kết quả trả về khi đóng màn tạo/sửa khoản chi (qua `Navigator.pop`) — cho
/// nơi gọi (danh sách khoản chi) biết chính xác khoản chi nào vừa đổi và đây
/// là tạo mới hay sửa, để cập nhật thẳng vào danh sách đang có mà không cần
/// gọi lại API danh sách.
class ExpenseChangeResult {
  const ExpenseChangeResult({required this.summary, required this.wasEdit});

  final ExpenseSummary summary;
  final bool wasEdit;
}

class ExpensePage {
  const ExpensePage({required this.items, required this.nextCursor, required this.total});

  final List<ExpenseSummary> items;
  final String? nextCursor;
  final int total;

  factory ExpensePage.fromJson(Map<String, dynamic> json) {
    return ExpensePage(
      items: (json['items'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(ExpenseSummary.fromJson)
          .toList(),
      nextCursor: json['nextCursor'] as String?,
      total: json['total'] as int,
    );
  }
}

/// Gọi API khoản chi (`/groups/:id/expenses`).
class ExpensesService {
  ExpensesService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// [body] đã đúng shape `CreateExpenseDto` phía backend — dựng bằng
  /// `buildSplitPayload()` cho phần `split`, xem `domain/split_method.dart`.
  /// Trả về khoản chi vừa tạo, để nơi gọi chèn thẳng vào danh sách đang có
  /// sẵn thay vì phải gọi lại API danh sách.
  Future<ExpenseSummary> createExpense(String groupId, Map<String, dynamic> body) async {
    final response = await _dio.post<Map<String, dynamic>>('/groups/$groupId/expenses', data: body);
    return ExpenseSummary.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  /// Danh sách khoản chi của nhóm, phân trang con trỏ (`cursor`/`nextCursor`).
  Future<ExpensePage> listExpenses(String groupId, {String? cursor}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/groups/$groupId/expenses',
      queryParameters: {if (cursor != null) 'cursor': cursor},
    );
    return ExpensePage.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  /// Tổng chi tiêu (MoneyString) của nhóm — ACTIVE + LOCKED, không tính đã xóa.
  Future<String> getTotalSpent(String groupId) async {
    final response = await _dio.get<Map<String, dynamic>>('/groups/$groupId/expenses/total');
    return (response.data!['data'] as Map<String, dynamic>)['total'] as String;
  }

  /// Chi tiết một khoản chi — dùng để điền sẵn màn sửa.
  Future<ExpenseDetail> getExpense(String expenseId) async {
    final response = await _dio.get<Map<String, dynamic>>('/expenses/$expenseId');
    return ExpenseDetail.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  /// [body] đã đúng shape `UpdateExpenseDto` phía backend, bắt buộc kèm `version`.
  /// Trả về khoản chi sau khi sửa, để nơi gọi cập nhật thẳng đúng dòng đang
  /// có trong danh sách thay vì phải gọi lại API danh sách.
  Future<ExpenseSummary> updateExpense(String expenseId, Map<String, dynamic> body) async {
    final response = await _dio.patch<Map<String, dynamic>>('/expenses/$expenseId', data: body);
    return ExpenseSummary.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  /// Đồng thuận khoản chi — chỉ khi có mạng (ĐT-13), không vào hàng đợi.
  Future<void> approveExpense(String expenseId) => _dio.post<void>('/expenses/$expenseId/approve');

  /// Không đồng thuận, [reason] bắt buộc (1–500 ký tự).
  Future<void> rejectExpense(String expenseId, String reason) =>
      _dio.post<void>('/expenses/$expenseId/reject', data: {'reason': reason});
}

final expensesServiceProvider = Provider<ExpensesService>((ref) {
  return ExpensesService(dio: ref.watch(dioProvider));
});
