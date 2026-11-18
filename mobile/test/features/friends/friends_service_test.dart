import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/friends/data/friends_service.dart';

void main() {
  test('getDebtSummaries follows cursor pages and parses debt data exactly', () async {
    final requests = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        requests.add(options);
        final data = options.queryParameters['cursor'] == null
            ? {
                'data': {
                  'items': [
                    {
                      'friendId': 'u1',
                      'netAmount': '12345678901234567890',
                      'sharedGroups': [
                        {'id': 'g1', 'name': 'Nhóm 1'}
                      ],
                      'remindedToday': true,
                    }
                  ],
                  'nextCursor': 'u1',
                },
              }
            : {
                'data': {
                  'items': [
                    {'friendId': 'u2', 'netAmount': '-50', 'sharedGroups': []}
                  ],
                  'nextCursor': null,
                },
              };
        handler.resolve(Response(requestOptions: options, statusCode: 200, data: data));
      }));
    final service = FriendsService(dio: dio);

    final summaries = await service.getDebtSummaries();

    expect(requests.map((request) => request.path), ['/friends/debt-summary', '/friends/debt-summary']);
    expect(requests.first.queryParameters, {'limit': 100});
    expect(requests.last.queryParameters, {'limit': 100, 'cursor': 'u1'});
    expect(summaries['u1']!.friendOwesMe, isTrue);
    expect(summaries['u1']!.netAmount, '12345678901234567890');
    expect(summaries['u1']!.sharedGroups.single.name, 'Nhóm 1');
    expect(summaries['u2']!.friendOwesMe, isFalse);
    expect(summaries['u1']!.remindedToday, isTrue);
    expect(summaries['u2']!.remindedToday, isFalse); // máy chủ cũ không gửi trường này
  });

  test('remindDebt posts to the friend-specific endpoint', () async {
    late RequestOptions request;
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        request = options;
        handler.resolve(Response(requestOptions: options, statusCode: 200));
      }));

    await FriendsService(dio: dio).remindDebt('u1');

    expect(request.method, 'POST');
    expect(request.path, '/friends/u1/remind-debt');
  });
}
