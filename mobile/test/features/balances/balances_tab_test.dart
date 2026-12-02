import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_finance.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/cache/sync_api.dart';
import 'package:group_expense/core/privacy/amount_visibility.dart';
import 'package:group_expense/core/widgets/amount_visibility_button.dart';
import 'package:group_expense/features/balances/presentation/balances_tab.dart';
import 'package:group_expense/features/balances/presentation/settlement_error_messages.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

import '../../support/in_memory_local_store.dart';

GroupDetail detail(List<GroupMember> members) => GroupDetail(
      id: 'g1',
      name: 'Nhóm',
      avatarUrl: null,
      status: 'ACTIVE',
      myRole: 'MEMBER',
      joinApproval: 'AUTO',
      members: members,
    );

GroupMember member(String id, String name) => GroupMember(
      id: id,
      userId: 'u-$id',
      displayName: name,
      avatarUrl: null,
      role: 'MEMBER',
      joinedAt: DateTime(2026, 1, 1),
    );

GroupFinanceSummary finance(Map<String, String> balances) => GroupFinanceSummary(
      totalSpent: '0',
      expenseCount: 0,
      latestSpentAt: null,
      balances: balances,
      memberIdByUserId: const {},
      synced: true,
    );

class _FakeProfile extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u-a', name: 'An', email: 'an@x');
}

/// Đếm số lượt làm mới thay vì gọi mạng.
class _CountingSyncEngine extends GroupSyncEngine {
  _CountingSyncEngine(this.onRefresh)
      : super(store: InMemoryLocalStore(), syncApi: SyncApi(dio: Dio()), groups: GroupsService(dio: Dio()));

  final void Function() onRefresh;

  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async => onRefresh();
}

void main() {
  testWidgets('danh sách số dư sắp theo giá trị, nói bằng chữ được nhận / cần trả, đánh dấu dòng của mình', (tester) async {
    final group = detail([member('a', 'An'), member('b', 'Bình'), member('c', 'Cường')]);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        groupFinanceProvider('g1').overrideWith(
          (ref) => Stream.value(finance({'a': '-50000', 'b': '100000', 'c': '-50000'})),
        ),
        userProfileNotifierProvider.overrideWith(() => _FakeProfile()),
      ],
      child: MaterialApp(home: Scaffold(body: BalancesTab(group: group))),
    ));
    await tester.pumpAndSettle();

    expect(find.text('được nhận'), findsOneWidget);
    expect(find.text('cần trả'), findsNWidgets(2));
    final texts = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).toList();
    expect(texts.indexOf('Bình') < texts.indexOf('An (Bạn)'), isTrue);
  });

  testWidgets('18.1: bấm con mắt thì số dư thành ***, bấm lại thì hiện, lựa chọn được lưu', (tester) async {
    final store = InMemoryLocalStore();
    final group = detail([member('a', 'An'), member('b', 'Bình')]);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        groupFinanceProvider('g1').overrideWith(
          (ref) => Stream.value(finance({'a': '-50000', 'b': '50000'})),
        ),
        userProfileNotifierProvider.overrideWith(() => _FakeProfile()),
      ],
      child: MaterialApp(
        home: Scaffold(
          appBar: AppBar(actions: const [AmountVisibilityButton()]),
          body: BalancesTab(group: group),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    // Số có dấu kèm nhãn chữ "được nhận / cần trả".
    expect(find.text('+50.000 đ'), findsOneWidget);
    expect(find.text('-50.000 đ'), findsOneWidget);

    await tester.tap(find.byTooltip('Ẩn số tiền'));
    await tester.pumpAndSettle();
    expect(find.text('***'), findsNWidgets(2));
    expect(find.textContaining('50.000 đ'), findsNothing);
    expect(find.text('Bình'), findsOneWidget);
    expect(await readAmountsHidden(store), isTrue);

    await tester.tap(find.byTooltip('Hiện số tiền'));
    await tester.pumpAndSettle();
    expect(find.text('***'), findsNothing);
    expect(find.text('+50.000 đ'), findsOneWidget);
    expect(find.text('-50.000 đ'), findsOneWidget);
    expect(await readAmountsHidden(store), isFalse);
  });

  testWidgets('18.1: đã chọn ẩn từ lần trước thì mở lên là ẩn sẵn', (tester) async {
    final group = detail([member('a', 'An'), member('b', 'Bình')]);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        initialAmountsHiddenProvider.overrideWithValue(true),
        groupFinanceProvider('g1').overrideWith(
          (ref) => Stream.value(finance({'a': '-50000', 'b': '50000'})),
        ),
        userProfileNotifierProvider.overrideWith(() => _FakeProfile()),
      ],
      child: MaterialApp(home: Scaffold(body: BalancesTab(group: group))),
    ));
    await tester.pumpAndSettle();

    expect(find.text('***'), findsNWidgets(2));
    expect(find.textContaining('50.000 đ'), findsNothing);
  });

  testWidgets('nhóm đã cân bằng hiện trạng thái rỗng', (tester) async {
    final group = detail([member('a', 'An'), member('b', 'Bình')]);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        groupFinanceProvider('g1').overrideWith((ref) => Stream.value(finance({'a': '0', 'b': '0'}))),
        userProfileNotifierProvider.overrideWith(() => _FakeProfile()),
      ],
      child: MaterialApp(home: Scaffold(body: BalancesTab(group: group))),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Nhóm đã cân bằng'), findsOneWidget);
  });

  testWidgets('tab Số dư kéo dữ liệu mỗi 30 giây khi đang hiện, dừng khi rời', (tester) async {
    var pulls = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        groupFinanceProvider('g1').overrideWith((ref) => Stream.value(finance({}))),
        userProfileNotifierProvider.overrideWith(() => _FakeProfile()),
        groupSyncEngineProvider.overrideWithValue(_CountingSyncEngine(() => pulls++)),
      ],
      child: MaterialApp(home: Scaffold(body: BalancesTab(group: detail([])))),
    ));
    await tester.pump(const Duration(seconds: 30));
    expect(pulls, 1);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
    expect(pulls, 1);
  });

  test('ánh xạ mã lỗi server sang tiếng Việt', () {
    expect(settlementErrorMessage('AMOUNT_EXCEEDS_LIMIT'), contains('vượt'));
    expect(settlementErrorMessage('PENDING_REQUEST_EXISTS'), contains('đã có yêu cầu'));
    expect(settlementErrorMessage(null), isNotEmpty);
  });
}
