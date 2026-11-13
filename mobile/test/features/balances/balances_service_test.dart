import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/balances/data/balances_service.dart';

void main() {
  test('getSuggestions đọc suggestions từ envelope data', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
        expect(o.path, '/groups/g1/settlements/suggestions');
        h.resolve(Response(
          requestOptions: o,
          statusCode: 200,
          data: {
            'data': {
              'suggestions': [
                {'fromMemberId': 'a', 'toMemberId': 'c', 'amount': '100000'},
              ],
            },
          },
        ));
      }));

    final items = await BalancesService(dio: dio).getSuggestions('g1');

    expect(items.single.fromMemberId, 'a');
    expect(items.single.toMemberId, 'c');
    expect(items.single.amount, '100000');
  });

  /*
  test('createRequest gửi đúng path và body', () async {
    Map<String, dynamic>? sent;
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
        expect(o.path, '/groups/g1/settlements/requests');
        sent = o.data as Map<String, dynamic>;
        h.resolve(Response(requestOptions: o, statusCode: 201, data: {'data': {}}));
      }));

    await BalancesService(dio: dio).createRequest('g1', toMemberId: 'b', amount: '30000');

    expect(sent, {'toMemberId': 'b', 'amount': '30000'});
  });
  */

  test('getBankWarnings đọc count', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
        expect(o.path, '/settlements/s1/bank-warnings');
        h.resolve(Response(requestOptions: o, statusCode: 200, data: {'data': {'count': 2}}));
      }));

    expect(await BalancesService(dio: dio).getBankWarnings('s1'), 2);
  });

  test('listMyPayables gửi page/limit và đọc trang', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
        expect(o.path, '/users/me/payables');
        expect(o.queryParameters, {'page': 2, 'limit': 20});
        h.resolve(Response(
          requestOptions: o,
          statusCode: 200,
          data: {
            'data': {
              'items': [
                {
                  'groupId': 'g1',
                  'groupName': 'Đà Lạt',
                  'memberId': 'm-ha',
                  'displayName': 'Hà',
                  'avatarUrl': null,
                  'amount': '200000',
                },
              ],
              'page': 2,
              'limit': 20,
              'total': 21,
              'totalAmount': '450000',
            },
          },
        ));
      }));

    final page = await BalancesService(dio: dio).listMyPayables(page: 2);

    expect(page.items.single.groupName, 'Đà Lạt');
    expect(page.items.single.memberId, 'm-ha');
    expect(page.items.single.amount, '200000');
    expect(page.totalAmount, '450000');
    expect(page.pageCount, 2);
  });
}
