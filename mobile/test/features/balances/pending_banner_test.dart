import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/privacy/amount_visibility.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/features/balances/domain/my_member.dart';
import 'package:group_expense/features/balances/presentation/pending_banner.dart';
import 'package:group_expense/features/balances/presentation/settlement_providers.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

CachedSettlement s(String status, String payee) => CachedSettlement(
      id: '$status-$payee',
      payerMemberId: 'a',
      payeeMemberId: payee,
      amount: '1000',
      status: status,
    );

class _Me extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u-me', name: 'Tôi', email: 'me@x');
}

GroupMember _m(String id, String userId, String name) =>
    GroupMember(id: id, userId: userId, displayName: name, avatarUrl: null, role: 'MEMBER', joinedAt: DateTime(2026));

final _group = GroupDetail(
  id: 'g1',
  name: 'Nhóm',
  avatarUrl: null,
  status: 'ACTIVE',
  myRole: 'MEMBER',
  joinApproval: 'AUTO',
  members: [_m('me', 'u-me', 'Tôi'), _m('a', 'u-a', 'An'), _m('b', 'u-b', 'Bình')],
);

CachedSettlement _awaiting(String id, String payer, String amount) =>
    CachedSettlement(id: id, payerMemberId: payer, payeeMemberId: 'me', amount: amount, status: 'AWAITING_CONFIRMATION');

Future<List<String>> _pump(WidgetTester tester, List<CachedSettlement> items, {bool hidden = false}) async {
  final taps = <String>[];
  await tester.pumpWidget(ProviderScope(
    overrides: [
      openSettlementsProvider('g1').overrideWith((ref) => Stream.value(items)),
      userProfileNotifierProvider.overrideWith(_Me.new),
      initialAmountsHiddenProvider.overrideWithValue(hidden),
    ],
    child: MaterialApp(
      home: Scaffold(body: PendingConfirmationBanner(group: _group, onTap: () => taps.add('plan'))),
    ),
  ));
  await tester.pumpAndSettle();
  return taps;
}

void main() {
  testWidgets('một khoản: nói rõ ai chuyển bao nhiêu, có nút Xác nhận', (tester) async {
    await _pump(tester, [_awaiting('s1', 'a', '50000')]);

    expect(find.text('An báo đã chuyển 50.000 đ cho bạn'), findsOneWidget);
    expect(find.text('Kiểm tra tài khoản, nhận được rồi thì xác nhận'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Xác nhận'), findsOneWidget);
  });

  testWidgets('nhiều khoản: số khoản, tổng tiền, tên người chuyển; bấm mở danh sách', (tester) async {
    final taps = await _pump(tester, [_awaiting('s1', 'a', '50000'), _awaiting('s2', 'b', '30000')]);

    expect(find.text('2 khoản tiền chờ bạn xác nhận'), findsOneWidget);
    expect(find.text('Tổng 80.000 đ · từ An, Bình'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Xác nhận'), findsNothing);

    await tester.tap(find.text('2 khoản tiền chờ bạn xác nhận'));
    expect(taps, ['plan']);
  });

  testWidgets('đang ẩn số tiền thì không lộ số trên banner', (tester) async {
    await _pump(tester, [_awaiting('s1', 'a', '50000')], hidden: true);
    expect(find.text('An báo đã chuyển *** cho bạn'), findsOneWidget);
  });

  testWidgets('không có khoản nào chờ mình thì không hiện gì', (tester) async {
    await _pump(tester, []);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(InkWell), findsNothing);
  });

  test('đếm chỉ thanh toán AWAITING_CONFIRMATION mà mình là bên nhận', () {
    final count = countAwaitingForMe(
      [
        s('AWAITING_CONFIRMATION', 'me'),
        s('AWAITING_CONFIRMATION', 'other'),
        s('PENDING', 'me'),
        s('AWAITING_CONFIRMATION', 'me'),
      ],
      myMemberId: 'me',
    );

    expect(count, 2);
  });

  test('không biết member của mình thì đếm 0', () {
    expect(countAwaitingForMe([s('AWAITING_CONFIRMATION', 'me')], myMemberId: null), 0);
  });

  test('myMemberIdOf tìm member theo userId, không có thì null', () {
    final group = GroupDetail(
      id: 'g1',
      name: 'Nhóm',
      avatarUrl: null,
      status: 'ACTIVE',
      myRole: 'MEMBER',
      joinApproval: 'AUTO',
      members: [
        GroupMember(id: 'm1', userId: 'u1', displayName: 'An', avatarUrl: null, role: 'MEMBER', joinedAt: DateTime(2026)),
      ],
    );

    expect(myMemberIdOf(group, 'u1'), 'm1');
    expect(myMemberIdOf(group, 'u2'), isNull);
    expect(myMemberIdOf(group, null), isNull);
  });
}
