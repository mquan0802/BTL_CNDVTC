import 'package:dio/dio.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/core/offline/cache/sync_api.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';

DioException connectionError() => DioException(
      requestOptions: RequestOptions(path: '/'),
      type: DioExceptionType.connectionError,
      error: ApiException.network('offline'),
    );

DioException httpError(int status) => DioException(
      requestOptions: RequestOptions(path: '/'),
      type: DioExceptionType.badResponse,
      error: ApiException(statusCode: status, errorCode: 'X', message: 'lỗi $status'),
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
