import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/features/balances/domain/my_member.dart';
import 'package:group_expense/features/balances/presentation/pending_banner.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';

CachedSettlement s(String status, String payee) => CachedSettlement(
      id: '$status-$payee',
      payerMemberId: 'a',
      payeeMemberId: payee,
      amount: '1000',
      status: status,
    );

void main() {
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
