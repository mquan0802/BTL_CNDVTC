import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';

void main() {
  test('GroupDetail đi được vòng toJson → fromJson', () {
    final detail = GroupDetail(
      id: 'g1',
      name: 'Đà Lạt',
      avatarUrl: null,
      status: 'ACTIVE',
      myRole: 'OWNER',
      joinApproval: 'REQUIRED',
      members: [
        GroupMember(id: 'm1', userId: 'u1', displayName: 'An', avatarUrl: null, role: 'OWNER', joinedAt: DateTime.utc(2026, 1, 1)),
      ],
    );
    final back = GroupDetail.fromJson(detail.toJson());
    expect(back.name, 'Đà Lạt');
    expect(back.members.single.joinedAt, DateTime.utc(2026, 1, 1));
  });

  test('GroupSummary giữ được myBalance qua toJson', () {
    const s = GroupSummary(id: 'g1', name: 'A', avatarUrl: null, status: 'ACTIVE', myRole: 'MEMBER', myBalance: '-5000');
    expect(GroupSummary.fromJson(s.toJson()).myBalance, '-5000');
  });

  test('CachedExpense đọc được mô tả và phần chia', () {
    final e = CachedExpense.fromJson({
      'id': 'e1',
      'title': 'Ăn trưa',
      'description': 'quán X',
      'amount': '90000',
      'paidByMemberId': 'm1',
      'createdByUserId': 'u1',
      'spentAt': '2026-09-28T12:00:00.000Z',
      'status': 'ACTIVE',
      'shares': [
        {'groupMemberId': 'm1', 'amount': '45000'},
      ],
      'revision': 7,
    });
    expect(e.description, 'quán X');
    expect(e.summary.shares.single.amount, '45000');
  });

  test('SyncMeta đi được vòng JSON, mặc định revision 0', () {
    expect(SyncMeta.empty.revision, 0);
    final m = SyncMeta(revision: 12, lastSyncedAt: DateTime.utc(2026, 10, 4, 8), lastSyncFailed: true);
    final back = SyncMeta.fromJson(m.toJson());
    expect(back.revision, 12);
    expect(back.lastSyncedAt, DateTime.utc(2026, 10, 4, 8));
    expect(back.lastSyncFailed, isTrue);
  });

  test('ChangesPage.fromJson', () {
    final p = ChangesPage.fromJson({
      'expenses': [
        {'id': 'e1'},
      ],
      'settlements': <dynamic>[],
      'revision': 9,
      'hasMore': true,
    });
    expect(p.expenses.single['id'], 'e1');
    expect(p.revision, 9);
    expect(p.hasMore, isTrue);
  });
}
