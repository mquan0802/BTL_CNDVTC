import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/features/sync/presentation/conflict_screen.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

void main() {
  late InMemoryLocalStore store;
  late OutboxStore outbox;
  late CountingOutboxSender sender;
  late String localId;

  Map<String, dynamic> srv({String status = 'LOCKED'}) => {
        ...expenseJson('e1', 'Ăn trưa', amount: '100000', status: status),
        'version': 4,
        'splitType': 'EQUAL',
        'updatedAt': '2026-11-01T00:00:00.000Z',
      };

  // Nạp dữ liệu TRONG thân testWidgets, không trong setUp: khóa tuần tự của OutboxStore tạo ở zone
  // của setUp sẽ kẹt ngoài vùng FakeAsync và làm treo các lệnh ghi sau đó (biên bản G3-7, lỗi gốc 1).
  Future<void> seed({String reason = 'EXPENSE_LOCKED', bool withServer = true}) async {
    store = InMemoryLocalStore();
    outbox = OutboxStore(store);
    sender = CountingOutboxSender();
    localId = await outbox.enqueueUpdate(
      groupId: 'g1',
      ownerUserId: 'u1',
      base: {...srv(status: 'ACTIVE'), 'version': 1},
      body: {'amount': '130000', 'paidByMemberId': 'm1', 'split': <String, dynamic>{}},
      preview: {...srv(status: 'ACTIVE'), 'amount': '130000'},
      clientTimestamp: DateTime.utc(2026, 11, 2),
    );
    await outbox.markConflict(localId, reason: reason, status: 400, message: 'x', server: withServer ? srv() : null);
  }

  Future<void> pump(WidgetTester tester, {String reason = 'EXPENSE_LOCKED', bool withServer = true}) async {
    await seed(reason: reason, withServer: withServer);
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        outboxStoreProvider.overrideWithValue(outbox),
        outboxSenderProvider.overrideWithValue(sender),
      ],
      child: MaterialApp(home: ConflictScreen(localId: localId)),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('hiện thông điệp LOCKED và giá trị máy chủ cạnh giá trị của bạn', (tester) async {
    await pump(tester);
    expect(find.textContaining('đã bị khóa'), findsOneWidget);
    expect(find.text('Gộp tay'), findsOneWidget);
    expect(find.text('Tạo khoản bù'), findsOneWidget);
    expect(find.text('Giữ bản máy chủ'), findsOneWidget);
    expect(find.text('100.000 đ'), findsWidgets);
    expect(find.text('130.000 đ'), findsWidgets);
  });

  testWidgets('Giữ bản máy chủ → xác nhận → đặt lý do bỏ USER_KEPT_SERVER và gửi', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Giữ bản máy chủ'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Giữ bản máy chủ'));
    await tester.pumpAndSettle();

    final op = (await outbox.pending('u1')).single;
    expect(op.discard, DiscardReason.userKeptServer);
    expect(op.conflict, isNull);
    expect(sender.flushes, 1);
  });

  testWidgets('không lấy được bản máy chủ → không hiện "Gửi lại" (không có gì để rebase)', (tester) async {
    await pump(tester, reason: 'VERSION_CONFLICT', withServer: false);
    expect(find.text('Không lấy được bản trên máy chủ.'), findsOneWidget);
    expect(find.text('Gửi lại'), findsNothing);
    expect(find.text('Giữ bản máy chủ'), findsOneWidget);
  });

  testWidgets('bấm "Gửi lại" hai lần liền → chỉ đóng màn xung đột, không đóng luôn màn bên dưới', (tester) async {
    await seed(reason: 'GROUP_ARCHIVED');
    await tester.pumpWidget(ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        outboxStoreProvider.overrideWithValue(outbox),
        outboxSenderProvider.overrideWithValue(sender),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => Scaffold(body: Builder(builder: (context) {
                  return TextButton(
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => ConflictScreen(localId: localId))),
                    child: const Text('màn trạng thái'),
                  );
                }))),
              ),
              child: const Text('màn gốc'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('màn gốc'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('màn trạng thái'));
    await tester.pumpAndSettle();

    // Gọi thẳng hai lần liền, trước khi lần đầu kịp chờ xong (bấm đúp nhanh hơn một khung hình).
    final resend = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Gửi lại')).onPressed!;
    resend();
    resend();
    await tester.pumpAndSettle();

    expect(find.text('màn trạng thái'), findsOneWidget);
    expect(sender.flushes, 1);
  });
}
