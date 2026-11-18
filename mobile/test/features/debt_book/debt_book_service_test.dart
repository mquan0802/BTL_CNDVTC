import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/debt_book/data/debt_book_service.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';

Dio _dio(List<RequestOptions> seen, Object Function(RequestOptions) reply) =>
    Dio(BaseOptions(baseUrl: 'http://test'))
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        seen.add(options);
        handler.resolve(Response(requestOptions: options, statusCode: 200, data: reply(options)));
      }));

void main() {
  test('listDebts đọc đúng số nợ (chuỗi, không mất chữ số) và các nhóm ẩn', () async {
    final seen = <RequestOptions>[];
    final service = DebtBookService(
      dio: _dio(seen, (_) => {
            'data': [
              {
                'friendId': 'u1',
                'displayName': 'An',
                'avatarUrl': null,
                'netAmount': '-12345678901234567890',
                'groups': [
                  {'id': 'g1', 'name': 'Tôi, An', 'memberCount': 2},
                ],
              },
            ],
          }),
    );

    final debts = await service.listDebts();

    expect(seen.single.path, '/hidden-groups/debts');
    expect(debts.single.netAmount, '-12345678901234567890');
    expect(debts.single.sign, -1);
    expect(debts.single.groups.single.memberCount, 2);
  });

  test('openHiddenGroup gửi danh sách bạn và trả groupId', () async {
    final seen = <RequestOptions>[];
    final service = DebtBookService(dio: _dio(seen, (_) => {'data': {'groupId': 'g9'}}));

    final groupId = await service.openHiddenGroup(['u1', 'u2']);

    expect(seen.single.method, 'POST');
    expect(seen.single.path, '/hidden-groups');
    expect(seen.single.data, {'memberUserIds': ['u1', 'u2']});
    expect(groupId, 'g9');
  });

  test('GroupDetail đọc kind; dữ liệu cũ trong kho ngoại tuyến không có kind thì là GROUP', () {
    final base = {
      'id': 'g1',
      'name': 'N',
      'avatarUrl': null,
      'status': 'ACTIVE',
      'myRole': 'MEMBER',
      'joinApproval': 'REQUIRED',
      'members': <dynamic>[],
    };
    expect(GroupDetail.fromJson({...base, 'kind': 'HIDDEN'}).isHidden, isTrue);
    expect(GroupDetail.fromJson(base).isHidden, isFalse);
    expect(GroupDetail.fromJson(GroupDetail.fromJson({...base, 'kind': 'HIDDEN'}).toJson()).isHidden, isTrue);
  });
}
