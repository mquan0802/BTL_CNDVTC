import 'package:dio/dio.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/core/offline/cache/sync_api.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/core/offline/sync/outbox_api.dart';
import 'package:group_expense/core/offline/sync/outbox_sender.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';

DioException connectionError() => DioException(
      requestOptions: RequestOptions(path: '/'),
      type: DioExceptionType.connectionError,
      error: ApiException.network('offline'),
    );

DioException httpError(int status, {String code = 'X'}) => DioException(
      requestOptions: RequestOptions(path: '/'),
      type: DioExceptionType.badResponse,
      error: ApiException(statusCode: status, errorCode: code, message: 'lỗi $status'),
    );

Map<String, dynamic> expenseJson(
  String id,
  String title, {
  String paidBy = 'm1',
  String status = 'ACTIVE',
  String amount = '10000',
  Map<String, String>? shares,
  DateTime? spentAt,
  String? description,
}) =>
    {
      'id': id,
      'title': title,
      'description': description,
      'amount': amount,
      'paidByMemberId': paidBy,
      'createdByUserId': 'u1',
      'spentAt': (spentAt ?? DateTime.utc(2026, 9, 28)).toIso8601String(),
      'status': status,
      'shares': [
        for (final e in (shares ?? {paidBy: amount}).entries) {'groupMemberId': e.key, 'amount': e.value},
      ],
    };

Map<String, dynamic> settlementJson(String id, String payer, String payee, String amount, String status) =>
    {'id': id, 'payerMemberId': payer, 'payeeMemberId': payee, 'amount': amount, 'status': status, 'confirmedAt': null};

GroupDetail groupDetail({String id = 'g1', String name = 'Chuyến đi Đà Lạt', List<GroupMember>? members}) => GroupDetail(
      id: id,
      name: name,
      avatarUrl: null,
      status: 'ACTIVE',
      myRole: 'OWNER',
      joinApproval: 'REQUIRED',
      members: members ??
          [
            GroupMember(id: 'm1', userId: 'u1', displayName: 'Hoài', avatarUrl: null, role: 'OWNER', joinedAt: DateTime.utc(2026)),
          ],
    );

/// Trả các trang theo `since`; [pages] thiếu `since` nào thì trả trang rỗng.
class FakeSyncApi implements SyncApi {
  FakeSyncApi({Map<int, ChangesPage>? pages}) : pages = pages ?? {};

  final Map<int, ChangesPage> pages;
  final calls = <int>[];
  Object? error;

  @override
  Future<ChangesPage> getChanges(String groupId, {required int since, int limit = 200}) async {
    calls.add(since);
    if (error != null) throw error!;
    return pages[since] ?? ChangesPage(expenses: const [], settlements: const [], revision: since, hasMore: false);
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeGroupsService implements GroupsService {
  FakeGroupsService({GroupDetail? detail, List<GroupSummary>? groups, Map<String, String>? balances})
      : detail = detail ?? groupDetail(),
        groups = groups ?? const [],
        balances = balances ?? const {};

  GroupDetail detail;
  List<GroupSummary> groups;
  Map<String, String> balances;
  Object? detailError;
  Object? listError;
  int detailCalls = 0;

  @override
  Future<GroupDetail> getDetail(String groupId) async {
    detailCalls++;
    if (detailError != null) throw detailError!;
    return detail;
  }

  @override
  Future<List<GroupSummary>> listMyGroups() async {
    if (listError != null) throw listError!;
    return groups;
  }

  @override
  Future<Map<String, String>> getBalances(String groupId) async => balances;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Máy chủ giả có chống trùng: cùng khóa thì trả lại đúng bản đã tạo.
class FakeOutboxApi implements OutboxApi {
  final keys = <String>[];
  final created = <String, Map<String, dynamic>>{};

  /// Mỗi lần gọi lấy lỗi đầu danh sách (nếu có) thay vì trả kết quả.
  final errors = <Object>[];

  @override
  Future<Map<String, dynamic>> createExpense(String groupId, Map<String, dynamic> body,
      {required String idempotencyKey}) async {
    keys.add(idempotencyKey);
    if (errors.isNotEmpty) throw errors.removeAt(0);
    return created.putIfAbsent(
      idempotencyKey,
      () => {
        ...expenseJson('srv-${created.length + 1}', body['title'] as String,
            amount: body['amount'] as String? ?? '10000'),
        'groupId': groupId,
        'version': 1,
      },
    );
  }

  /// Khoản chi trên máy chủ giả, theo id (dạng ExpenseResponse: có version, updatedAt).
  final server = <String, Map<String, dynamic>>{};
  final updates = <Map<String, dynamic>>[];
  final deletes = <String>[];
  final gets = <String>[];
  final discards = <Map<String, dynamic>>[];

  /// Lỗi cho GET (lấy bản máy chủ) — tách khỏi [errors] của các lệnh ghi.
  final getErrors = <Object>[];

  @override
  Future<Map<String, dynamic>> updateExpense(String expenseId, Map<String, dynamic> body,
      {required String idempotencyKey}) async {
    keys.add(idempotencyKey);
    updates.add({...body});
    if (errors.isNotEmpty) throw errors.removeAt(0);
    final current = server[expenseId]!;
    final next = {
      ...current,
      for (final e in body.entries)
        if (e.key != 'version' && e.key != 'split') e.key: e.value,
      'version': (current['version'] as int) + 1,
    };
    return server[expenseId] = next;
  }

  @override
  Future<void> deleteExpense(String expenseId, {required String idempotencyKey}) async {
    keys.add(idempotencyKey);
    deletes.add(expenseId);
    if (errors.isNotEmpty) throw errors.removeAt(0);
    final current = server[expenseId];
    if (current != null) server[expenseId] = {...current, 'status': 'DELETED'};
  }

  @override
  Future<Map<String, dynamic>> getExpense(String expenseId) async {
    gets.add(expenseId);
    if (getErrors.isNotEmpty) throw getErrors.removeAt(0);
    return server[expenseId]!;
  }

  @override
  Future<void> discardOfflineChange(String expenseId, Map<String, dynamic> payload,
      {required String idempotencyKey}) async {
    keys.add(idempotencyKey);
    if (errors.isNotEmpty) throw errors.removeAt(0);
    discards.add({'expenseId': expenseId, 'key': idempotencyKey, ...payload});
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Bộ gửi giả cho widget test: chỉ đếm số lần được gọi.
class CountingOutboxSender implements OutboxSender {
  int flushes = 0;
  int cancels = 0;

  @override
  Future<void> flush() async => flushes++;

  @override
  void cancelRetry() => cancels++;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
