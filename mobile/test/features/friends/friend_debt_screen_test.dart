import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/features/balances/data/balances_service.dart';
import 'package:group_expense/features/debt_book/data/debt_book_service.dart';
import 'package:group_expense/features/friends/data/friends_service.dart';
import 'package:group_expense/features/friends/presentation/friend_debt_screen.dart';

import '../../support/screen_sizes.dart';

class _FakeFriends implements FriendsService {
  _FakeFriends(this.detail);
  FriendDebtDetail detail;
  int loads = 0;

  @override
  Future<FriendDebtDetail> getDebtDetail(String friendId) async {
    loads++;
    return detail;
  }

  @override
  Future<Map<String, FriendDebtSummary>> getDebtSummaries() async => const {};

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBalances implements BalancesService {
  final calls = <String>[];

  @override
  Future<void> createManual(String groupId, {required String toMemberId, required String amount}) async =>
      calls.add('manual:$groupId:$toMemberId:$amount');

  @override
  Future<void> confirm(String settlementId) async => calls.add('confirm:$settlementId');

  @override
  Future<void> decline(String settlementId) async => calls.add('decline:$settlementId');

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDebtBook implements DebtBookService {
  @override
  Future<List<FriendDebt>> listDebts() async => const [];

  @override
  Future<DebtBookExpensePage> listExpenses({
    String? cursor,
    int limit = 20,
    DebtBookFilter filter = const DebtBookFilter(),
  }) async =>
      const DebtBookExpensePage(items: [], nextCursor: null);

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SyncLog implements GroupSyncEngine {
  final refreshed = <String>[];

  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async => refreshed.add(groupId);

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _book = FriendDebtSource(
  groupId: 'g-book',
  hidden: true,
  name: 'An, Tôi',
  otherMemberNames: [],
  myMemberId: 'm-me',
  friendMemberId: 'm-an',
  amount: '-80000',
);
const _trio = FriendDebtSource(
  groupId: 'g-trio',
  hidden: true,
  name: 'An, Chi, Tôi',
  otherMemberNames: ['Chi'],
  myMemberId: 'm-me-2',
  friendMemberId: 'm-an-2',
  amount: '50000',
  openSettlement: OpenSettlement(id: 's-1', status: 'AWAITING_CONFIRMATION', amount: '50000', payerIsMe: false),
);
const _group = FriendDebtSource(
  groupId: 'g-dalat',
  hidden: false,
  name: 'Đà Lạt',
  otherMemberNames: ['Chi', 'Dũng'],
  myMemberId: 'm-me-3',
  friendMemberId: 'm-an-3',
  amount: '60000',
);

FriendDebtDetail _detail(List<FriendDebtSource> sources, String net) => FriendDebtDetail(
      friendId: 'u-an',
      displayName: 'An',
      avatarUrl: null,
      netAmount: net,
      remindedToday: false,
      sources: sources,
    );

Future<(_FakeFriends, _FakeBalances, _SyncLog)> _pump(WidgetTester tester, FriendDebtDetail detail) async {
  final friends = _FakeFriends(detail);
  final balances = _FakeBalances();
  final sync = _SyncLog();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      friendsServiceProvider.overrideWithValue(friends),
      balancesServiceProvider.overrideWithValue(balances),
      debtBookServiceProvider.overrideWithValue(_FakeDebtBook()),
      groupSyncEngineProvider.overrideWithValue(sync),
    ],
    child: const MaterialApp(home: FriendDebtScreen(friendId: 'u-an')),
  ));
  await tester.pumpAndSettle();
  return (friends, balances, sync);
}

void main() {
  testWidgets('tổng ròng và từng nguồn: nhãn Chi riêng / Chi riêng · cùng Chi / tên nhóm, đúng nút cho từng chiều',
      (tester) async {
    await _pump(tester, _detail([_book, _trio, _group], '30000'));

    expect(find.text('An nợ bạn 30.000 đ'), findsOneWidget);
    expect(find.textContaining('mỗi nguồn vẫn trả riêng'), findsOneWidget);
    expect(find.text('Chi riêng'), findsOneWidget);
    expect(find.text('Chi riêng · cùng Chi'), findsOneWidget);
    expect(find.text('Đà Lạt'), findsOneWidget);
    // Mình nợ ở Sổ nợ: trả được ngay.
    expect(find.text('Thanh toán'), findsOneWidget);
    expect(find.text('Tôi đã chuyển'), findsOneWidget);
    // An báo đã chuyển ở khoản ba người: mình xác nhận.
    expect(find.text('Đã nhận'), findsOneWidget);
    expect(find.text('Chưa nhận'), findsOneWidget);
    expect(find.text('Đang chờ An chuyển'), findsOneWidget);
    expect(find.text('Nhắc nợ'), findsOneWidget);
  });

  testWidgets('"Tôi đã chuyển" ghi thanh toán thủ công ở đúng nguồn, đồng bộ nhóm đó và tải lại', (tester) async {
    final (friends, balances, sync) = await _pump(tester, _detail([_book], '-80000'));
    final loadsBefore = friends.loads;
    friends.detail = _detail(const [], '0');

    await tester.tap(find.text('Tôi đã chuyển'));
    await tester.pumpAndSettle();

    expect(balances.calls, ['manual:g-book:m-an:80000']);
    expect(sync.refreshed, ['g-book']);
    expect(friends.loads, greaterThan(loadsBefore));
    expect(find.text('Đã cân bằng'), findsOneWidget);
    expect(find.text('Tôi đã chuyển'), findsNothing);
  });

  testWidgets('"Đã nhận" xác nhận thanh toán đang chờ', (tester) async {
    final (_, balances, _) = await _pump(tester, _detail([_trio], '50000'));

    await tester.tap(find.text('Đã nhận'));
    await tester.pumpAndSettle();

    expect(balances.calls, ['confirm:s-1']);
  });

  testWidgets('không tràn ở máy nhỏ', (tester) async {
    useScreen(tester, smallPhone);
    await _pump(tester, _detail([_book, _trio, _group], '30000'));
  });
}
