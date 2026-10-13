import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/expenses/presentation/create_expense_screen.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

class _Me extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u1', name: 'An', email: 'an@x');
}

class _Offline extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.offline;
}

class _Online extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.online;
}

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

class _DeviceOnline extends DeviceOnlineNotifier {
  @override
  bool build() => true;
}

class _NoopEngine implements GroupSyncEngine {
  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _members = [
  GroupMember(id: 'm1', userId: 'u1', displayName: 'An', avatarUrl: null, role: 'OWNER', joinedAt: DateTime.utc(2026)),
  GroupMember(id: 'm2', userId: 'u2', displayName: 'Bình', avatarUrl: null, role: 'MEMBER', joinedAt: DateTime.utc(2026)),
];

void main() {
  late InMemoryLocalStore store;
  late OutboxStore outbox;
  late CountingOutboxSender sender;

  setUp(() async {
    store = InMemoryLocalStore();
    outbox = OutboxStore(store);
    sender = CountingOutboxSender();
    await store.putAll(Boxes.groups, {Boxes.detailKey('g1'): groupDetail(members: _members).toJson()});
  });

  Future<void> pump(
    WidgetTester tester, {
    bool offline = true,
    bool serverDown = false,
    String? pendingLocalId,
    String? deadLocalId,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          outboxStoreProvider.overrideWithValue(outbox),
          outboxSenderProvider.overrideWithValue(sender),
          groupSyncEngineProvider.overrideWithValue(_NoopEngine()),
          userProfileNotifierProvider.overrideWith(_Me.new),
          networkStatusProvider.overrideWith((offline || serverDown) ? _Offline.new : _Online.new),
          deviceOnlineProvider.overrideWith(offline ? _DeviceOffline.new : _DeviceOnline.new),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) =>
                      CreateExpenseScreen(groupId: 'g1', pendingLocalId: pendingLocalId, deadLocalId: deadLocalId),
                )),
                child: const Text('mở'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  Future<void> fillAndSave(WidgetTester tester, {String title = 'Ăn trưa', String amount = '100000'}) async {
    await tester.enterText(find.byType(TextField).at(0), title);
    await tester.enterText(find.byType(TextField).at(2), amount);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lưu khoản chi'));
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();
  }

  testWidgets('ngoại tuyến: lưu → vào hàng đợi kèm phần chia, gọi gửi, đóng màn, báo sẽ đồng bộ', (tester) async {
    await pump(tester);
    await fillAndSave(tester);

    final op = (await outbox.pending('u1')).single;
    expect(op.groupId, 'g1');
    expect(op.body['title'], 'Ăn trưa');
    expect(op.body['split'], {'kind': 'EQUAL', 'participants': ['m1', 'm2']});
    expect((op.preview['shares'] as List).length, 2);
    expect(sender.flushes, 1);
    expect(find.text('mở'), findsOneWidget);
    expect(find.text('Đã lưu, sẽ đồng bộ khi có mạng'), findsOneWidget);
  });

  testWidgets('có mạng: cũng xếp hàng trước rồi đóng ngay', (tester) async {
    await pump(tester, offline: false);
    await fillAndSave(tester);
    expect((await outbox.pending('u1')).length, 1);
    expect(find.text('Đã thêm khoản chi'), findsOneWidget);
  });

  testWidgets('máy có mạng nhưng máy chủ chết: nút ảnh vô hiệu đúng lý do; lưu báo đúng lý do', (tester) async {
    await pump(tester, offline: false, serverDown: true);

    final button = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Chọn ảnh'));
    expect(button.onPressed, isNull);
    expect(find.text('Không kết nối được máy chủ — có thể thêm ảnh sau'), findsOneWidget);

    await fillAndSave(tester);
    expect((await outbox.pending('u1')).length, 1);
    expect(find.text('Đã lưu, sẽ đồng bộ khi máy chủ phản hồi lại'), findsOneWidget);
  });

  testWidgets('ngoại tuyến: nút chọn ảnh vô hiệu kèm giải thích', (tester) async {
    await pump(tester);
    final button = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Chọn ảnh'));
    expect(button.onPressed, isNull);
    expect(find.text('Cần mạng để đính kèm ảnh — có thể thêm sau khi đồng bộ'), findsOneWidget);
  });

  testWidgets('ngoại tuyến, nhóm chưa từng tải về máy → báo cần mạng thay vì quay mãi', (tester) async {
    await store.deleteAll(Boxes.groups, [Boxes.detailKey('g1')]);
    await pump(tester);
    expect(find.text('Cần kết nối mạng một lần để tải nhóm này'), findsOneWidget);
  });

  testWidgets('sửa khoản chi đang chờ: điền sẵn, lưu đè đúng mục, giữ khóa', (tester) async {
    final id = await outbox.enqueueCreate(
      groupId: 'g1',
      ownerUserId: 'u1',
      body: {
        'title': 'Cũ',
        'amount': '50000',
        'paidByMemberId': 'm1',
        'spentAt': '2026-10-09T05:00:00.000Z',
        'split': {'kind': 'EQUAL', 'participants': ['m1', 'm2']},
      },
      preview: {'title': 'Cũ', 'amount': '50000', 'paidByMemberId': 'm1', 'spentAt': '2026-10-09T05:00:00.000Z', 'shares': <dynamic>[]},
    );
    await pump(tester, pendingLocalId: id);
    expect(find.text('Cũ'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'Mới');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lưu khoản chi'));
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();

    final op = (await outbox.pending('u1')).single;
    expect(op.localId, id);
    expect(op.body['title'], 'Mới');
  });

  testWidgets('sửa đúng lúc khoản chi đang được gửi → từ chối, giữ màn và dữ liệu đã nhập', (tester) async {
    final id = await outbox.enqueueCreate(
      groupId: 'g1',
      ownerUserId: 'u1',
      body: {
        'title': 'Cũ',
        'amount': '50000',
        'paidByMemberId': 'm1',
        'spentAt': '2026-10-09T05:00:00.000Z',
        'split': {'kind': 'EQUAL', 'participants': ['m1', 'm2']},
      },
      preview: {'title': 'Cũ', 'amount': '50000', 'paidByMemberId': 'm1', 'spentAt': '2026-10-09T05:00:00.000Z', 'shares': <dynamic>[]},
    );
    await pump(tester, pendingLocalId: id);
    await outbox.beginSend('u1');

    await tester.enterText(find.byType(TextField).at(0), 'Mới');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lưu khoản chi'));
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();

    expect(find.text('Khoản chi vừa được gửi lên máy chủ. Cần có mạng để sửa.'), findsOneWidget);
    expect(find.text('Mới'), findsOneWidget);
    expect((await outbox.find(id))!.body['title'], 'Cũ');
  });

  testWidgets('sửa và gửi lại mục chết → về hàng chờ với dữ liệu mới, cùng khóa', (tester) async {
    final id = await outbox.enqueueCreate(
      groupId: 'g1',
      ownerUserId: 'u1',
      body: {
        'title': 'Bị từ chối',
        'amount': '50000',
        'paidByMemberId': 'm2',
        'spentAt': '2026-10-09T05:00:00.000Z',
        'split': {'kind': 'EQUAL', 'participants': ['m1', 'm2']},
      },
      preview: {'title': 'Bị từ chối', 'amount': '50000', 'paidByMemberId': 'm2', 'spentAt': '2026-10-09T05:00:00.000Z', 'shares': <dynamic>[]},
    );
    await outbox.beginSend('u1');
    await outbox.markDead(id, status: 400, code: 'INVALID_PAID_BY', message: 'x');

    await pump(tester, deadLocalId: id);
    await tester.enterText(find.byType(TextField).at(0), 'Đã sửa');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lưu khoản chi'));
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();

    expect(await outbox.dead('u1'), isEmpty);
    final op = (await outbox.pending('u1')).single;
    expect(op.localId, id);
    expect(op.body['title'], 'Đã sửa');
    expect(sender.flushes, 1);
  });
}
