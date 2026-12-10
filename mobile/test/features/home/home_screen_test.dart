import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/offline/cache/group_finance.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/core/router/app_router.dart';
import 'package:group_expense/features/expenses/data/expenses_service.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/home/presentation/home_screen.dart';
import 'package:group_expense/features/notifications/presentation/unread_count_provider.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

import '../../support/in_memory_local_store.dart';

class _Profile extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u1', name: 'Hoài', email: 'hoai@example.com');
}

GroupSummary group(String id, String? balance) =>
    GroupSummary(id: id, name: 'Nhóm $id', avatarUrl: null, status: 'ACTIVE', myRole: 'MEMBER', myBalance: balance);

OutboxOp op(String id) => OutboxOp(
      localId: id,
      op: OutboxOp.createExpense,
      groupId: 'g1',
      ownerUserId: 'u1',
      createdAt: DateTime.utc(2026),
      body: const {},
      preview: const {},
    );

Future<void> _pump(
  WidgetTester tester, {
  List<GroupSummary> groups = const [],
  ConnectivityState connectivity = ConnectivityState.online,
  OutboxSnapshot snapshot = const OutboxSnapshot(pending: [], dead: [], sendingIds: <String>{}),
  Map<String, GroupFinanceSummary> finances = const {},
  LocalStore? store,
}) async {
  final router = GoRouter(routes: [
    GoRoute(path: AppRoute.home, builder: (_, __) => const HomeScreen()),
    GoRoute(path: AppRoute.payables, builder: (_, __) => const Scaffold(body: Text('MÀN BẠN CẦN TRẢ'))),
    GoRoute(path: AppRoute.syncStatus, builder: (_, __) => const Scaffold(body: Text('MÀN ĐỒNG BỘ'))),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      userProfileNotifierProvider.overrideWith(_Profile.new),
      myGroupsProvider.overrideWith((ref) => Stream.value(groups)),
      myGroupsOpenRefreshProvider.overrideWith((ref) async {}),
      outboxSnapshotProvider.overrideWith((ref) => Stream.value(snapshot)),
      connectivityStateProvider.overrideWithValue(connectivity),
      unreadCountProvider.overrideWith((ref) async => 0),
      if (store != null) localStoreProvider.overrideWithValue(store),
      // Nhóm không có số tự tính trong kho → Stream rỗng (chưa có giá trị), màn dùng myBalance máy chủ.
      for (final g in groups)
        groupFinanceProvider(g.id).overrideWith(
            (ref) => finances[g.id] == null ? const Stream.empty() : Stream.value(finances[g.id]!)),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
}

/// Mở dropdown đang hiện [current] rồi chọn [next] trong menu.
Future<void> _pick(WidgetTester tester, String current, String next) async {
  await tester.ensureVisible(find.text(current));
  await tester.tap(find.text(current));
  await tester.pumpAndSettle();
  await tester.tap(find.text(next).last);
  await tester.pumpAndSettle();
}

/// Nút kiểu biểu đồ chỉ hiện icon: bấm icon [current] rồi chọn [next] trong menu.
Future<void> _pickStyle(WidgetTester tester, IconData current, String next) async {
  await tester.ensureVisible(find.byIcon(current));
  await tester.tap(find.byIcon(current));
  await tester.pumpAndSettle();
  await tester.tap(find.text(next).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('đầu trang hiện tên thật, không còn thanh tab', (tester) async {
    await _pump(tester);

    expect(find.text('Hoài'), findsOneWidget);
    expect(find.text('Nguyễn T.Hoài'), findsNothing);
    expect(find.byType(TabBar), findsNothing);
  });

  testWidgets('thẻ số dư cộng từ myBalance của các nhóm', (tester) async {
    await _pump(tester, groups: [group('a', '1000000'), group('b', '-300000'), group('c', '-150000')]);

    expect(find.text('+550.000 đ'), findsOneWidget);
    expect(find.text('+1.000.000 đ'), findsOneWidget);
    // Home không còn danh sách nhóm.
    expect(find.text('Nhóm a'), findsNothing);
    expect(find.text('-450.000 đ'), findsOneWidget);
  });

  testWidgets('nhóm đã đồng bộ trên máy: số dư tự tính từ kho thắng myBalance cũ của máy chủ', (tester) async {
    // Máy chủ còn báo +100.000 (danh sách nhóm chưa đồng bộ lại), kho đã có khoản chi mới: tôi nợ 20.000.
    await _pump(tester, groups: [group('a', '100000')], finances: {
      'a': const GroupFinanceSummary(
        totalSpent: '0',
        expenseCount: 0,
        latestSpentAt: null,
        balances: {'m1': '-20000'},
        memberIdByUserId: {'u1': 'm1'},
        synced: true,
      ),
    });

    expect(find.text('-20.000 đ'), findsWidgets);
    expect(find.text('+100.000 đ'), findsNothing);
  });

  testWidgets('thống kê: phần chia cho tôi (không cộng số tôi trả hộ), theo nhóm, đã trả so với phần của tôi', (tester) async {
    // Khổ điện thoại hẹp 360dp: hai dropdown và chú giải không được tràn.
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ExpenseSummary expense(String id, String paidBy, Map<String, String> shares) => ExpenseSummary(
          id: id,
          title: id,
          amount: shares.values.map(int.parse).fold(0, (a, b) => a + b).toString(),
          paidByMemberId: paidBy,
          createdByUserId: 'u1',
          spentAt: DateTime.now(),
          status: 'ACTIVE',
          shares: [for (final s in shares.entries) ExpenseShareSummary(groupMemberId: s.key, amount: s.value)],
        );
    await _pump(tester, groups: [group('a', '0')], finances: {
      'a': GroupFinanceSummary(
        totalSpent: '0',
        expenseCount: 2,
        latestSpentAt: null,
        balances: const {},
        memberIdByUserId: const {'u1': 'm1'},
        synced: true,
        expenses: [
          // Người khác trả, tôi được chia 30.000.
          expense('e1', 'm2', {'m1': '30000', 'm2': '30000'}),
          // Tôi trả hộ 70.000 nhưng không có tên trong khoản chi → không tính.
          expense('e2', 'm1', {'m2': '70000'}),
          expense('e3', 'm1', {'m1': '12000'}),
        ],
      ),
    });

    expect(find.text('Thống kê chi tiêu'), findsOneWidget);
    expect(find.text('42.000 đ'), findsOneWidget);

    await tester.tap(find.text('Năm'));
    await tester.pumpAndSettle();
    expect(find.text('Năm nay · phần được chia cho bạn'), findsOneWidget);
    expect(find.text('42.000 đ'), findsOneWidget);

    // Theo nhóm, vẽ tròn: một nhóm chiếm 100%.
    await _pick(tester, 'Riêng của tôi', 'Theo nhóm');
    await _pickStyle(tester, Icons.bar_chart_rounded, 'Tròn');
    expect(find.text('Nhóm a'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);

    // Tôi trả e2 (70.000) + e3 (12.000) = 82.000, phần của tôi 42.000 → chênh +40.000; tròn 66% / 34%.
    await _pick(tester, 'Theo nhóm', 'Đã trả & phần của bạn');
    expect(find.text('+40.000 đ'), findsOneWidget);
    expect(find.text('82.000 đ'), findsOneWidget);
    expect(find.text('66%'), findsOneWidget);
    expect(find.text('34%'), findsOneWidget);
    expect(find.text('Bạn trả hộ người khác nhiều hơn phần của mình.'), findsOneWidget);

    // Thanh ngang cùng dữ liệu.
    await _pickStyle(tester, Icons.pie_chart_rounded, 'Thanh ngang');
    expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
  });

  testWidgets('dữ liệu và kiểu biểu đồ đã chọn được lưu trên máy, mở lại vẫn giữ', (tester) async {
    final store = InMemoryLocalStore();
    await store.putAll(Boxes.uiPrefs, {
      'homeChart': {'kind': 'group', 'style': 'pie'},
    });
    await _pump(tester, store: store);

    expect(find.text('Tuần này · phần của bạn theo từng nhóm'), findsOneWidget);
    expect(find.byIcon(Icons.pie_chart_rounded), findsOneWidget);

    await _pick(tester, 'Theo nhóm', 'Đã trả & phần của bạn');
    expect(await store.get(Boxes.uiPrefs, 'homeChart'), {'kind': 'paidVsShare', 'style': 'pie'});
  });

  testWidgets('tổng bằng 0 → Đã cân bằng', (tester) async {
    await _pump(tester, groups: [group('a', '100000'), group('b', '-100000')]);

    expect(find.text('Đã cân bằng'), findsOneWidget);
  });

  testWidgets('có nhóm thiếu myBalance → ba số hiện "—"', (tester) async {
    await _pump(tester, groups: [group('a', '100000'), group('b', null)]);

    expect(find.text('—'), findsNWidgets(3));
  });

  testWidgets('nhãn đồng bộ: Đã đồng bộ, bấm mở màn Trạng thái đồng bộ', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('Đã đồng bộ'));
    await tester.pumpAndSettle();

    expect(find.text('MÀN ĐỒNG BỘ'), findsOneWidget);
  });

  testWidgets('nhãn đồng bộ: thay đổi chờ gửi', (tester) async {
    await _pump(tester, snapshot: OutboxSnapshot(pending: [op('1'), op('2')], dead: const [], sendingIds: const {}));

    expect(find.text('2 chờ đồng bộ'), findsOneWidget);
  });

  testWidgets('nhãn đồng bộ: thay đổi cần xử lý thắng thay đổi chờ gửi', (tester) async {
    await _pump(tester, snapshot: OutboxSnapshot(pending: [op('1')], dead: [op('2')], sendingIds: const {}));

    expect(find.text('1 cần xử lý'), findsOneWidget);
  });

  testWidgets('nhãn đồng bộ: ngoại tuyến thắng mọi trạng thái', (tester) async {
    await _pump(
      tester,
      connectivity: ConnectivityState.deviceOffline,
      snapshot: OutboxSnapshot(pending: [op('1')], dead: const [], sendingIds: const {}),
    );

    expect(find.text('Ngoại tuyến'), findsOneWidget);
  });

  testWidgets('bấm nút Thanh toán mở màn Bạn cần trả', (tester) async {
    await _pump(tester);

    await tester.ensureVisible(find.text('Thanh toán'));
    await tester.tap(find.text('Thanh toán'));
    await tester.pumpAndSettle();

    expect(find.text('MÀN BẠN CẦN TRẢ'), findsOneWidget);
  });

  testWidgets('bấm ô Bạn nợ mở màn Bạn cần trả', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('Bạn nợ'));
    await tester.pumpAndSettle();

    expect(find.text('MÀN BẠN CẦN TRẢ'), findsOneWidget);
  });

  test('lời chào theo giờ trong ngày', () {
    expect(greetingFor(DateTime(2026, 1, 1, 6)), 'Chào buổi sáng,');
    expect(greetingFor(DateTime(2026, 1, 1, 11)), 'Chào buổi trưa,');
    expect(greetingFor(DateTime(2026, 1, 1, 13)), 'Chào buổi chiều,');
    expect(greetingFor(DateTime(2026, 1, 1, 18)), 'Chào buổi tối,');
  });
}
