import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/core/router/app_router.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/features/debt_book/data/debt_book_queue.dart';
import 'package:group_expense/features/debt_book/data/debt_book_service.dart';
import 'package:group_expense/features/debt_book/presentation/debt_book_screen.dart';
import 'package:group_expense/features/expenses/presentation/expense_detail_sheet.dart';
import 'package:group_expense/features/friends/data/friends_service.dart';
import 'package:group_expense/features/friends/presentation/friend_debt_screen.dart';
import 'package:group_expense/features/profile/data/profile_service.dart';
import 'package:group_expense/features/profile/data/profile_storage.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';
import '../../support/screen_sizes.dart';
import '../groups/group_detail_screen_test.dart' show FakeProfileService, FakeProfileStorage;

class _FakeDebtBook implements DebtBookService {
  _FakeDebtBook(this.debts, this.pages);
  final List<FriendDebt> debts;

  /// Theo cursor: null là trang đầu.
  Map<String?, DebtBookExpensePage> pages;
  final opened = <List<String>>[];
  final cursors = <String?>[];
  final filters = <DebtBookFilter>[];

  @override
  Future<List<FriendDebt>> listDebts() async => debts;

  @override
  Future<DebtBookExpensePage> listExpenses({
    String? cursor,
    int limit = 20,
    DebtBookFilter filter = const DebtBookFilter(),
  }) async {
    cursors.add(cursor);
    filters.add(filter);
    return pages[cursor] ?? const DebtBookExpensePage(items: [], nextCursor: null);
  }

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
  Future<FriendDebtDetail> getDebtDetail(String friendId) async => FriendDebtDetail(
        friendId: friendId,
        displayName: 'An',
        avatarUrl: null,
        netAmount: '150000',
        remindedToday: false,
        sources: const [],
      );

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoopSync implements GroupSyncEngine {
  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

FriendDebt _debt(String id, String name, String amount) =>
    FriendDebt(friendId: id, displayName: name, avatarUrl: null, netAmount: amount, groups: const []);

DebtBookExpense _expense(String id, String title, {bool paidByMe = true, String payer = 'Tôi'}) => DebtBookExpense(
      id: id,
      groupId: 'g1',
      spentAt: DateTime(2026, 11, 18),
      title: title,
      amount: '300000',
      payerName: payer,
      paidByMe: paidByMe,
      otherMemberNames: const ['An'],
      myShare: paidByMe ? '150000' : '100000',
    );

Future<_FakeDebtBook> _pump(
  WidgetTester tester, {
  List<FriendDebt> debts = const [],
  Map<String?, DebtBookExpensePage> pages = const {},
  LocalStore? store,
  Stream<DebtBookQueue>? queue,
}) async {
  final fake = _FakeDebtBook(debts, pages);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => const DebtBookScreen()),
    GoRoute(
      path: AppRoute.createExpense,
      builder: (_, state) => Text('create:${state.uri.queryParameters['groupId']}'),
    ),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      debtBookServiceProvider.overrideWithValue(fake),
      friendsServiceProvider.overrideWithValue(_FakeFriends()),
      groupSyncEngineProvider.overrideWithValue(_NoopSync()),
      localStoreProvider.overrideWithValue(store ?? InMemoryLocalStore()),
      profileStorageProvider.overrideWithValue(FakeProfileStorage()),
      profileServiceProvider.overrideWithValue(FakeProfileService()),
      debtBookQueueProvider.overrideWith((ref) => queue ?? Stream.value(const DebtBookQueue())),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return fake;
}

void main() {
  testWidgets('hai thẻ được nợ / đang nợ; mỗi thẻ chỉ mở người đúng chiều → màn "Nợ với X"', (tester) async {
    await _pump(tester, debts: [_debt('u1', 'An', '150000'), _debt('u2', 'Bình', '-50000'), _debt('u3', 'Chi', '0')]);

    expect(find.text('Bạn được nợ'), findsOneWidget);
    expect(find.text('150.000 đ'), findsOneWidget);
    expect(find.text('1 người nợ bạn'), findsOneWidget);
    expect(find.text('Bạn đang nợ'), findsOneWidget);
    expect(find.text('50.000 đ'), findsOneWidget);
    expect(find.text('Bạn nợ 1 người'), findsOneWidget);

    await tester.tap(find.text('Bạn đang nợ'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Bình'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'An'), findsNothing);
    Navigator.of(tester.element(find.widgetWithText(ListTile, 'Bình'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bạn được nợ'));
    await tester.pumpAndSettle();
    // Người đã cân bằng không có trong danh sách chọn.
    expect(find.text('Chi'), findsNothing);
    await tester.tap(find.text('An'));
    await tester.pumpAndSettle();

    expect(find.byType(FriendDebtScreen), findsOneWidget);
  });

  testWidgets('bảng lọc: Ai trả + Thời gian chỉ áp dụng khi bấm Áp dụng; Xóa lọc đưa về mặc định', (tester) async {
    final fake = await _pump(tester);
    // Không còn chip lọc cũ.
    expect(find.text('Ai trả'), findsNothing);

    await tester.tap(find.byTooltip('Lọc'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Bạn bè trả'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Tháng này'));
    await tester.pumpAndSettle();
    // Chưa bấm Áp dụng thì chưa gọi lại máy chủ.
    expect(fake.filters.last.isEmpty, isTrue);
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();

    final now = DateTime.now();
    expect(fake.filters.last.payer, DebtBookPayer.others);
    expect(fake.filters.last.from, DateTime(now.year, now.month));
    expect(fake.filters.last.to, DateTime(now.year, now.month + 1));
    expect(find.text('Đang lọc: Bạn bè trả · Tháng này'), findsOneWidget);
    expect(find.text('Không có khoản nào khớp'), findsOneWidget);

    await tester.tap(find.text('Xóa lọc'));
    await tester.pumpAndSettle();
    expect(fake.filters.last.isEmpty, isTrue);
    expect(find.textContaining('Đang lọc'), findsNothing);
  });

  testWidgets('tìm theo tên khoản: gửi q sau khi ngừng gõ, ô tìm không mất khi danh sách tải lại', (tester) async {
    final fake = await _pump(tester);

    await tester.enterText(find.byType(TextField), 'an trua');
    await tester.pump(const Duration(milliseconds: 100));
    expect(fake.filters.where((f) => f.q == 'an trua'), isEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(fake.filters.last.q, 'an trua');
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('an trua'), findsOneWidget);
  });

  testWidgets('chỉ hiện khoản chi (ai trả, phần của mình), không có thanh toán', (tester) async {
    await _pump(tester, pages: {
      null: DebtBookExpensePage(
        items: [_expense('e1', 'Ăn trưa'), _expense('e2', 'Taxi', paidByMe: false, payer: 'An')],
        nextCursor: null,
      ),
    });

    expect(find.text('Ăn trưa'), findsOneWidget);
    // Chia dòng: người cùng khoản một dòng, ai trả và ngày một dòng.
    expect(find.text('Với An'), findsNWidgets(2));
    expect(find.text('Bạn trả'), findsOneWidget);
    expect(find.text('An trả · phần bạn 100.000 đ'), findsOneWidget);
    expect(find.text('18/11/2026'), findsNWidgets(2));
    expect(find.textContaining('đã trả'), findsNothing);
  });

  testWidgets('cuộn tới cuối thì tải trang sau theo nextCursor', (tester) async {
    final fake = await _pump(tester, pages: {
      null: DebtBookExpensePage(
        items: [for (var i = 0; i < 20; i++) _expense('e$i', 'Khoản $i')],
        nextCursor: 'c1',
      ),
      'c1': DebtBookExpensePage(items: [_expense('e-last', 'Khoản cuối')], nextCursor: null),
    });

    await tester.dragUntilVisible(find.text('Khoản cuối'), find.byType(ListView), const Offset(0, -300));

    expect(fake.cursors, [null, 'c1']);
  });

  // Màn thêm khoản chi xếp khoản vào hàng đợi rồi đóng ngay; khoản lên máy chủ sau đó. Sổ nợ đọc thẳng API nên phải
  // tải lại khi hàng đợi báo đã gửi xong, không chỉ lúc màn thêm khoản đóng.
  testWidgets('hàng đợi gửi xong một nhóm thì tải lại dòng thời gian', (tester) async {
    final fake = await _pump(tester);
    expect(fake.cursors, [null]);

    ProviderScope.containerOf(tester.element(find.byType(DebtBookScreen)))
        .read(serverWriteTickProvider.notifier)
        .bump();
    await tester.pumpAndSettle();

    expect(fake.cursors, [null, null]);
  });

  // Giống màn nhóm: khoản vừa lưu nằm trong hàng đợi trên máy nên hiện ngay, không đợi máy chủ.
  testWidgets('khoản vừa ghi hiện ngay kèm nhãn; gửi xong không nháy; trang mới về thì chỉ còn một dòng',
      (tester) async {
    final queue = StreamController<DebtBookQueue>();
    addTearDown(queue.close);
    final pending = _expense('l1', 'Cà phê sáng').withSync(SyncState.pending);
    final fake = await _pump(tester, queue: queue.stream);

    queue.add(DebtBookQueue(creates: [pending]));
    await tester.pumpAndSettle();
    expect(find.text('Cà phê sáng'), findsOneWidget);
    expect(find.text('Chờ đồng bộ'), findsOneWidget);

    // Gửi xong: thao tác rời hàng đợi trước khi máy chủ trả trang mới — dòng vẫn còn, bỏ nhãn.
    queue.add(const DebtBookQueue());
    await tester.pumpAndSettle();
    expect(find.text('Cà phê sáng'), findsOneWidget);
    expect(find.text('Chờ đồng bộ'), findsNothing);

    // Trang mới từ máy chủ có bản thật (id khác) — bản giữ tạm biến mất, chỉ còn một dòng.
    fake.pages = {
      null: DebtBookExpensePage(items: [_expense('e-that', 'Cà phê sáng')], nextCursor: null),
    };
    ProviderScope.containerOf(tester.element(find.byType(DebtBookScreen)))
        .read(serverWriteTickProvider.notifier)
        .bump();
    await tester.pumpAndSettle();
    expect(find.text('Cà phê sáng'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('khoản đang chờ cũng theo ô tìm kiếm', (tester) async {
    final fake = await _pump(
      tester,
      queue: Stream.value(DebtBookQueue(creates: [_expense('l1', 'Cà phê').withSync(SyncState.pending)])),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cà phê'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'an trua');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(fake.filters.last.q, 'an trua');
    expect(find.text('Cà phê'), findsNothing);
  });

  testWidgets('chưa có khoản nào: hiện hướng dẫn ghi khoản; hai thẻ ghi "Không ai nợ bạn" / "sòng phẳng"',
      (tester) async {
    await _pump(tester);

    expect(find.text('Không ai nợ bạn'), findsOneWidget);
    expect(find.text('Bạn đã sòng phẳng'), findsOneWidget);

    expect(find.textContaining('Chưa ghi khoản nào'), findsOneWidget);
  });

  testWidgets('Ghi khoản → chọn bạn → Tiếp: mở nhóm ẩn rồi mở màn thêm khoản chi với groupId', (tester) async {
    final fake = await _pump(tester);

    await tester.tap(find.byTooltip('Ghi khoản'));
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

  testWidgets('chạm một khoản: mở bảng chi tiết khoản, không vào màn nhóm', (tester) async {
    final store = InMemoryLocalStore();
    await store.putAll(Boxes.groups, {Boxes.detailKey('g1'): groupDetail().toJson()});
    await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): expenseJson('e1', 'Ăn trưa', amount: '300000')});
    await _pump(tester, store: store, pages: {
      null: DebtBookExpensePage(items: [_expense('e1', 'Ăn trưa')], nextCursor: null),
    });

    await tester.tap(find.text('Ăn trưa'));
    // Đọc kho máy (stream của repository) cần vài vòng thời gian thật ngoài vùng fake-async của testWidgets.
    for (var i = 0; i < 50 && find.byType(ExpenseDetailSheet).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.byType(ExpenseDetailSheet), findsOneWidget);
  });

  testWidgets('không tràn ở máy nhỏ', (tester) async {
    useScreen(tester, smallPhone);
    await _pump(
      tester,
      debts: [_debt('u1', 'Nguyễn Văn Một Cái Tên Rất Dài', '123456789')],
      pages: {
        null:
            DebtBookExpensePage(items: [_expense('e1', 'Một khoản có tên rất rất dài cho máy nhỏ')], nextCursor: null),
      },
    );
  });
}
