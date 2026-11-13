import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/recurring/data/recurring_service.dart';
import 'package:group_expense/features/recurring/domain/debt_reminder_models.dart';

const _ruleJson = {
  'id': 'r1',
  'groupId': 'g1',
  'kind': 'DEBT_REMINDER',
  'title': 'Nhắc nợ',
  'categoryId': null,
  'cadence': 'MONTHLY',
  'amount': null,
  'defaultSplit': null,
  'paidByMemberId': null,
  'requiresConfirmation': true,
  'isActive': true,
  'nextRunAt': '2026-12-05T13:00:00.000Z',
  'endsOn': null,
  'pausedAt': null,
  'pauseReason': null,
};

/// Dio giả: ghi lại request rồi trả `data` bọc trong envelope.
({Dio dio, List<RequestOptions> requests}) fakeDio(Object? data) {
  final requests = <RequestOptions>[];
  final dio = Dio(BaseOptions(baseUrl: 'http://test'))
    ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      requests.add(o);
      h.resolve(Response(requestOptions: o, statusCode: 200, data: {'data': data}));
    }));
  return (dio: dio, requests: requests);
}

void main() {
  test('createRule gửi POST đúng path, body và đọc quy tắc trả về', () async {
    final fake = fakeDio(_ruleJson);
    final body = {'kind': 'DEBT_REMINDER', 'title': 'Nhắc nợ', 'cadence': 'MONTHLY'};

    final rule = await RecurringService(dio: fake.dio).createRule('g1', body);

    expect(fake.requests.single.method, 'POST');
    expect(fake.requests.single.path, '/groups/g1/recurring-rules');
    expect(fake.requests.single.data, body);
    expect(rule.kind, 'DEBT_REMINDER');
  });

  test('updateRule gửi PATCH', () async {
    final fake = fakeDio(_ruleJson);

    await RecurringService(dio: fake.dio).updateRule('r1', {'title': 'Mới'});

    expect(fake.requests.single.method, 'PATCH');
    expect(fake.requests.single.path, '/recurring-rules/r1');
  });

  test('listRules đọc danh sách', () async {
    final fake = fakeDio([_ruleJson]);

    final rules = await RecurringService(dio: fake.dio).listRules('g1');

    expect(fake.requests.single.path, '/groups/g1/recurring-rules');
    expect(rules.single.id, 'r1');
  });

  test('listPending đọc số gợi ý', () async {
    final fake = fakeDio([
      {
        'id': 'run1',
        'ruleId': 'r1',
        'groupId': 'g1',
        'title': 'Tiền điện',
        'periodKey': 'k',
        'scheduledFor': '2026-12-01T01:00:00.000Z',
        'amount': '500000',
        'status': 'PENDING',
      },
    ]);

    final runs = await RecurringService(dio: fake.dio).listPending();

    expect(fake.requests.single.path, '/recurring-rules/pending');
    expect(runs.single.amount, '500000');
  });

  test('listRuns đọc lịch sử kỳ', () async {
    final fake = fakeDio([
      {
        'id': 'run1',
        'ruleId': 'r1',
        'periodKey': 'k',
        'scheduledFor': '2026-12-01T01:00:00.000Z',
        'status': 'COMPLETED',
        'expenseId': 'e1',
      },
    ]);

    final runs = await RecurringService(dio: fake.dio).listRuns('r1');

    expect(fake.requests.single.path, '/recurring-rules/r1/runs');
    expect(runs.single.expenseId, 'e1');
  });

  test('confirmRun gửi số tiền thực tế', () async {
    final fake = fakeDio({});

    await RecurringService(dio: fake.dio).confirmRun('run1', '523400');

    expect(fake.requests.single.path, '/recurring-runs/run1/confirm');
    expect(fake.requests.single.data, {'amount': '523400'});
  });

  test('các lệnh còn lại gọi đúng path', () async {
    final fake = fakeDio(_ruleJson);
    final service = RecurringService(dio: fake.dio);

    await service.pauseRule('r1');
    await service.resumeRule('r1');
    await service.deleteRule('r1');
    await service.skipRun('run1');

    expect(fake.requests.map((r) => '${r.method} ${r.path}'), [
      'POST /recurring-rules/r1/pause',
      'POST /recurring-rules/r1/resume',
      'DELETE /recurring-rules/r1',
      'POST /recurring-runs/run1/skip',
    ]);
  });

  test('listDebtors gửi page/limit và đọc trang', () async {
    final fake = fakeDio({
      'items': [
        {'memberId': 'm1', 'displayName': 'Hà', 'avatarUrl': null, 'amount': '500000', 'remindedToday': true},
      ],
      'page': 2,
      'limit': 20,
      'total': 21,
    });

    final page = await RecurringService(dio: fake.dio).listDebtors('g1', page: 2);

    expect(fake.requests.single.path, '/groups/g1/debtors');
    expect(fake.requests.single.queryParameters, {'page': 2, 'limit': 20});
    expect(page.items.single.displayName, 'Hà');
    expect(page.items.single.remindedToday, isTrue);
    expect(page.pageCount, 2);
  });

  test('remindDebtors gửi danh sách ID hoặc all, đọc kết quả ba nhóm', () async {
    final fake = fakeDio({
      'sent': ['m1'],
      'alreadyReminded': ['m2'],
      'notOwing': <String>[],
    });
    final service = RecurringService(dio: fake.dio);

    final result = await service.remindDebtors('g1', memberIds: ['m1', 'm2']);
    await service.remindDebtors('g1', all: true);

    expect(fake.requests.map((r) => '${r.method} ${r.path}'), [
      'POST /groups/g1/debt-reminders',
      'POST /groups/g1/debt-reminders',
    ]);
    expect(fake.requests[0].data, {
      'debtorMemberIds': ['m1', 'm2'],
    });
    expect(fake.requests[1].data, {'all': true});
    expect(result.sent, ['m1']);
    expect(result.alreadyReminded, ['m2']);
  });

  test('remindResultMessage chỉ ghép phần khác 0', () {
    expect(
      remindResultMessage(const RemindResult(sent: ['a', 'b', 'c'], alreadyReminded: ['d'], notOwing: ['e'])),
      'Đã gửi 3 người · 1 người đã được nhắc trước đó · 1 người đã hết nợ',
    );
    expect(remindResultMessage(const RemindResult(sent: ['a'], alreadyReminded: [], notOwing: [])), 'Đã gửi 1 người');
    expect(remindResultMessage(const RemindResult(sent: [], alreadyReminded: [], notOwing: [])), 'Không có ai để nhắc');
  });

  test('DebtorPage.pageCount: rỗng vẫn là 1 trang', () {
    expect(const DebtorPage(items: [], page: 1, limit: 20, total: 0).pageCount, 1);
    expect(const DebtorPage(items: [], page: 1, limit: 20, total: 40).pageCount, 2);
  });
}
