import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/auth/auth_service.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';
import 'package:group_expense/features/sync/presentation/sync_status_banner.dart';
import 'package:group_expense/features/sync/presentation/sync_status_screen.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

class _Me extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u1', name: 'An', email: 'an@x');
}

void main() {
  late InMemoryLocalStore store;
  late OutboxStore outbox;
  late CountingOutboxSender sender;

  // Nạp trong thân test, không trong setUp (khóa tuần tự của OutboxStore kẹt zone — biên bản G3-7).
  Future<void> seed({bool empty = false}) async {
    store = InMemoryLocalStore();
    outbox = OutboxStore(store);
    sender = CountingOutboxSender();
    if (empty) return;
    Map<String, dynamic> base(String id) => {...expenseJson(id, 'Khoản $id'), 'version': 1};
    final a = await outbox.enqueueUpdate(
        groupId: 'g1',
        ownerUserId: 'u1',
        base: base('e1'),
        body: {'title': 'x'},
        preview: base('e1'),
        clientTimestamp: DateTime.utc(2026));
    await outbox.markConflict(a, reason: 'INVALID_SPLIT', status: 400, message: 'x', server: base('e1'));
    await outbox.enqueueDelete(groupId: 'g1', ownerUserId: 'u1', base: base('e2'), clientTimestamp: DateTime.utc(2026));
    await outbox.enqueueCreate(
        groupId: 'g1', ownerUserId: 'u1', body: {'title': 'Mới'}, preview: expenseJson('n', 'Khoản mới'));
  }

  Future<void> pump(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        outboxStoreProvider.overrideWithValue(outbox),
        outboxSenderProvider.overrideWithValue(sender),
        userProfileNotifierProvider.overrideWith(_Me.new),
        authStatusProvider.overrideWith((ref) async => AuthStatus.authenticated),
      ],
      child: MaterialApp(home: home),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('liệt kê đúng số thao tác cần xử lý / đang chờ; Thử lại ngay gọi gửi', (tester) async {
    await seed();
    await pump(tester, const SyncStatusScreen());

    expect(find.text('Cần xử lý (1)'), findsOneWidget);
    expect(find.text('Đang chờ (2)'), findsOneWidget);
    expect(find.text('Khoản e1'), findsOneWidget);
    await tester.tap(find.text('Thử lại ngay'));
    await tester.pump();
    expect(sender.flushes, 1);
  });

  testWidgets('hàng đợi trống → "Mọi thay đổi đã được đồng bộ"', (tester) async {
    await seed(empty: true);
    await pump(tester, const SyncStatusScreen());
    expect(find.text('Mọi thay đổi đã được đồng bộ'), findsOneWidget);
  });

  testWidgets('dải: có xung đột → "cần xử lý"; chỉ có thao tác chờ → "chờ đồng bộ"', (tester) async {
    await seed();
    // Dựng thẳng, không qua `watchSnapshot().first`: hủy stream trong vùng FakeAsync của testWidgets bị treo.
    final all = OutboxSnapshot(pending: await outbox.pending('u1'), dead: await outbox.dead('u1'), sendingIds: const {});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SyncStatusBanner(snapshot: all, onTap: () {}))));
    expect(find.text('1 thay đổi cần xử lý'), findsOneWidget);

    final waitingOnly = OutboxSnapshot(pending: all.waiting, dead: const [], sendingIds: const {});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SyncStatusBanner(snapshot: waitingOnly, onTap: () {}))));
    expect(find.text('2 thay đổi chờ đồng bộ'), findsOneWidget);
  });
}
