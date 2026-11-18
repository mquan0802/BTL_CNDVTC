import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/router/app_router.dart';
import 'package:group_expense/features/debt_book/data/debt_book_service.dart';
import 'package:group_expense/features/debt_book/presentation/debt_book_screen.dart';
import 'package:group_expense/features/friends/data/friends_service.dart';

import '../../support/screen_sizes.dart';

class _FakeDebtBook implements DebtBookService {
  _FakeDebtBook(this.debts);
  final List<FriendDebt> debts;
  final opened = <List<String>>[];

  @override
  Future<List<FriendDebt>> listDebts() async => debts;

  @override
  Future<String> openHiddenGroup(List<String> friendIds) async {
    opened.add(friendIds);
    return 'g-new';
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFriends implements FriendsService {
  @override
  Future<List<Friend>> getFriends() async => const [
        Friend(id: 'u1', displayName: 'An', avatarUrl: null),
        Friend(id: 'u2', displayName: 'Bình', avatarUrl: null),
      ];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

FriendDebt _debt(String id, String name, String amount) => FriendDebt(
      friendId: id,
      displayName: name,
      avatarUrl: null,
      netAmount: amount,
      groups: [HiddenGroupRef(id: 'g-$id', name: 'Tôi, $name', memberCount: 2)],
    );

Future<_FakeDebtBook> _pump(WidgetTester tester, List<FriendDebt> debts) async {
  final fake = _FakeDebtBook(debts);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => const DebtBookScreen()),
    GoRoute(
      path: AppRoute.createExpense,
      builder: (_, state) => Text('create:${state.uri.queryParameters['groupId']}'),
    ),
    GoRoute(path: '${AppRoute.debtBook}/:id', builder: (_, state) => Text('group:${state.pathParameters['id']}')),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      debtBookServiceProvider.overrideWithValue(fake),
      friendsServiceProvider.overrideWithValue(_FakeFriends()),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return fake;
}

void main() {
  testWidgets('hiện hai chiều nợ và "Đã cân bằng"', (tester) async {
    await _pump(tester, [_debt('u1', 'An', '150000'), _debt('u2', 'Bình', '-50000'), _debt('u3', 'Chi', '0')]);

    expect(find.textContaining('An nợ bạn'), findsOneWidget);
    expect(find.textContaining('Bạn nợ Bình'), findsOneWidget);
    expect(find.text('Đã cân bằng'), findsOneWidget);
  });

  testWidgets('chưa có khoản nào: hiện hướng dẫn ghi khoản', (tester) async {
    await _pump(tester, []);

    expect(find.textContaining('Chưa ghi khoản nào'), findsOneWidget);
  });

  testWidgets('Ghi khoản → chọn bạn → Tiếp: mở nhóm ẩn rồi mở màn thêm khoản chi với groupId', (tester) async {
    final fake = await _pump(tester, []);

    await tester.tap(find.text('Ghi khoản'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('An'));
    await tester.tap(find.text('Bình'));
    await tester.pump();
    await tester.tap(find.text('Tiếp (2)'));
    await tester.pumpAndSettle();

    expect(fake.opened, [
      ['u1', 'u2'],
    ]);
    expect(find.text('create:g-new'), findsOneWidget);
  });

  testWidgets('chạm một người bạn rồi chọn sổ nợ: mở chi tiết nhóm ẩn', (tester) async {
    await _pump(tester, [_debt('u1', 'An', '150000')]);

    await tester.tap(find.text('An'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tôi, An'));
    await tester.pumpAndSettle();

    expect(find.text('group:g-u1'), findsOneWidget);
  });

  testWidgets('không tràn ở máy nhỏ', (tester) async {
    useScreen(tester, smallPhone);
    await _pump(tester, [_debt('u1', 'Nguyễn Văn Một Cái Tên Rất Dài', '123456789')]);
  });
}
