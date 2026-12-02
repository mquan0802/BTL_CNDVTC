import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/network/dio_client.dart';
// ImagePickerPlatform không được image_picker xuất lại; gói này đã có sẵn qua image_picker.
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/core/offline/sync/clock_offset.dart';
import 'package:group_expense/features/expenses/data/expense_categories_service.dart';
import 'package:group_expense/features/expenses/presentation/create_expense_screen.dart';
import 'package:group_expense/features/expenses/presentation/receipt_viewer.dart';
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

class _FakePicker extends ImagePickerPlatform {
  _FakePicker([Uint8List? bytes])
      : bytes = bytes ??
            base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

  final Uint8List bytes;

  @override
  Future<XFile?> getImageFromSource({required ImageSource source, ImagePickerOptions options = const ImagePickerOptions()}) async =>
      XFile.fromData(bytes, name: 'hoa-don.png');
}

/// Mạng rớt đúng lúc tải ảnh lên.
class _NoNetworkAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) =>
      throw DioException(requestOptions: options, type: DioExceptionType.connectionError);

  @override
  void close({bool force = false}) {}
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
    String? expenseId,
    String? conflictLocalId,
    String? compensateLocalId,
    String? groupId = 'g1',
    List<Override> extra = const [],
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
          clockOffsetProvider.overrideWithValue(ClockOffset(deviceNow: () => DateTime.utc(2026, 11, 11))),
          ...extra,
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) =>
                      CreateExpenseScreen(
                    groupId: groupId,
                    pendingLocalId: pendingLocalId,
                    deadLocalId: deadLocalId,
                    expenseId: expenseId,
                    conflictLocalId: conflictLocalId,
                    compensateLocalId: compensateLocalId,
                  ),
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

  testWidgets('mở từ Trang chủ mà chỉ có một nhóm → chọn sẵn nhóm, hiện luôn form', (tester) async {
    await store.putAll(Boxes.groups, {
      Boxes.listKey: {
        'items': [
          const GroupSummary(id: 'g1', name: 'Chuyến đi Đà Lạt', avatarUrl: null, status: 'ACTIVE', myRole: 'OWNER')
              .toJson(),
        ],
      },
    });
    await pump(tester, groupId: null);

    expect(find.byKey(const Key('expense-amount-field')), findsOneWidget);
  });

  testWidgets('báo còn thiếu gì trên nút Lưu; số tiền đọc lại có dấu chấm', (tester) async {
    await pump(tester);
    expect(find.text('Còn thiếu: tên khoản chi, số tiền'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'Ăn trưa');
    await tester.pump();
    expect(find.text('Còn thiếu: số tiền'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('expense-amount-field')), '1500000');
    await tester.pump();
    expect(find.text('= 1.500.000 đ'), findsOneWidget);
    expect(find.textContaining('Còn thiếu'), findsNothing);
  });

  testWidgets('chia đều: bỏ chọn hết thì giữ trống (không tự tick lại), nút chọn/bỏ chọn tất cả', (tester) async {
    await pump(tester);
    bool checked(int i) => tester.widget<CheckboxListTile>(find.byType(CheckboxListTile).at(i)).value!;
    expect([checked(0), checked(1)], [true, true]);

    await tester.tap(find.text('Bỏ chọn tất cả'));
    await tester.pump();
    expect([checked(0), checked(1)], [false, false]);

    await tester.tap(find.byType(CheckboxListTile).at(1));
    await tester.pump();
    await tester.tap(find.byType(CheckboxListTile).at(1));
    await tester.pump();
    expect([checked(0), checked(1)], [false, false]);

    await tester.tap(find.text('Chọn tất cả'));
    await tester.pump();
    expect([checked(0), checked(1)], [true, true]);
  });

  Future<void> fillAndSave(WidgetTester tester, {String title = 'Ăn trưa', String amount = '100000'}) async {
    await tester.enterText(find.byType(TextField).at(0), title);
    await tester.enterText(find.byKey(const Key('expense-amount-field')), amount);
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

  testWidgets('số tiền: bỏ số 0 thừa ở đầu; số tiền 0 → báo "lớn hơn 0", không xếp hàng', (tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField).at(0), 'Ăn trưa');
    await tester.enterText(find.byKey(const Key('expense-amount-field')), '0150000');
    await tester.pump();
    expect(find.widgetWithText(TextField, '150000'), findsOneWidget);
    expect(find.text('= 150.000 đ'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('expense-amount-field')), '000');
    await tester.pumpAndSettle();
    expect(find.text('Còn thiếu: số tiền lớn hơn 0'), findsOneWidget);
    await tester.ensureVisible(find.text('Lưu khoản chi'));
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();

    expect(find.text('Số tiền phải lớn hơn 0'), findsOneWidget);
    expect(await outbox.pending('u1'), isEmpty);
  });

  testWidgets('mở từ Trang chủ, đổi nhóm → bỏ người trả và phần chia của nhóm cũ', (tester) async {
    final otherMembers = [
      GroupMember(id: 'n1', userId: 'u1', displayName: 'An', avatarUrl: null, role: 'OWNER', joinedAt: DateTime.utc(2026)),
      GroupMember(id: 'n2', userId: 'u3', displayName: 'Chi', avatarUrl: null, role: 'MEMBER', joinedAt: DateTime.utc(2026)),
    ];
    await store.putAll(Boxes.groups, {
      Boxes.listKey: {
        'items': [
          const GroupSummary(id: 'g1', name: 'Chuyến đi Đà Lạt', avatarUrl: null, status: 'ACTIVE', myRole: 'OWNER')
              .toJson(),
          const GroupSummary(id: 'g2', name: 'Phòng trọ', avatarUrl: null, status: 'ACTIVE', myRole: 'OWNER').toJson(),
        ],
      },
      Boxes.detailKey('g2'): groupDetail(id: 'g2', name: 'Phòng trọ', members: otherMembers).toJson(),
    });
    await pump(tester, groupId: null);

    await tester.tap(find.text('Chọn nhóm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chuyến đi Đà Lạt').last);
    await tester.pumpAndSettle();
    // Nhóm cũ: người trả là Bình, chia "Tùy chỉnh" có nhập phần của An.
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bình').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tùy chỉnh'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(2), '30000');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chuyến đi Đà Lạt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phòng trọ').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'Tiền điện');
    await tester.enterText(find.byKey(const Key('expense-amount-field')), '100000');
    await tester.enterText(find.byType(TextField).at(2), '60000');
    await tester.enterText(find.byType(TextField).at(3), '40000');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lưu khoản chi'));
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();

    final op = (await outbox.pending('u1')).single;
    expect(op.groupId, 'g2');
    expect(op.body['paidByMemberId'], 'n1');
    expect(op.body['split'], {
      'kind': 'EXACT',
      'amounts': {'n1': '60000', 'n2': '40000'},
    });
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

  testWidgets('chọn ảnh lúc có mạng, tải ảnh thất bại khi lưu → báo gỡ ảnh, không xếp hàng, giữ màn', (tester) async {
    ImagePickerPlatform.instance = _FakePicker();
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))..httpClientAdapter = _NoNetworkAdapter();
    await pump(tester, offline: false, extra: [dioProvider.overrideWithValue(dio)]);

    await tester.ensureVisible(find.text('Chọn ảnh'));
    await tester.tap(find.text('Chọn ảnh'));
    await tester.pumpAndSettle();
    await fillAndSave(tester);

    expect(find.textContaining('Không tải được ảnh hóa đơn'), findsOneWidget);
    expect(find.textContaining('Gỡ ảnh'), findsOneWidget);
    expect(await outbox.pending('u1'), isEmpty);
    expect(sender.flushes, 0);
    expect(find.text('Lưu khoản chi'), findsOneWidget);
  });

  testWidgets('chọn ảnh quá 5MB → báo ngay lúc chọn, không giữ ảnh', (tester) async {
    ImagePickerPlatform.instance = _FakePicker(Uint8List(5 * 1024 * 1024 + 1));
    await pump(tester, offline: false);

    await tester.ensureVisible(find.text('Chọn ảnh'));
    await tester.tap(find.text('Chọn ảnh'));
    await tester.pumpAndSettle();

    expect(find.text('Ảnh vượt quá giới hạn 5MB, chọn ảnh khác'), findsOneWidget);
    expect(find.text('Chọn ảnh'), findsOneWidget);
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
  Map<String, dynamic> synced({String status = 'ACTIVE', String createdBy = 'u1'}) => {
        ...expenseJson('e1', 'Ăn trưa', amount: '100000', shares: {'m1': '50000', 'm2': '50000'}),
        'createdByUserId': createdBy,
        'status': status,
        'version': 2,
        'splitType': 'EQUAL',
        'receiptUrl': null,
        'updatedAt': '2026-11-01T00:00:00.000Z',
      };

  group('G3-8: sửa / xóa khoản đã đồng bộ, gộp tay, khoản bù', () {
    testWidgets('sửa khi ngoại tuyến: điền từ kho, lưu → thao tác UPDATE chỉ chứa phần đổi', (tester) async {
      await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): synced()});
      await pump(tester, expenseId: 'e1');

      expect(find.text('Ăn trưa'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'Ăn tối');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lưu thay đổi'));
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pumpAndSettle();

      final op = (await outbox.pending('u1')).single;
      expect(op.op, OutboxOp.updateExpense);
      expect(op.targetId, 'e1');
      expect(op.body, {'title': 'Ăn tối'});
      expect(op.base!['version'], 2);
      expect(op.clientTimestamp, DateTime.utc(2026, 11, 11));
      expect(sender.flushes, 1);
      expect(find.text('Đã lưu, sẽ đồng bộ khi có mạng'), findsOneWidget);
    });

    testWidgets('khoản cũ chia "Theo suất" (đã bỏ) mở lại dạng Tùy chỉnh với số tiền đã lưu', (tester) async {
      await store.putAll(Boxes.expenses, {
        Boxes.itemKey('g1', 'e1'): {
          ...synced(),
          ...expenseJson('e1', 'Ăn trưa', amount: '100000', shares: {'m1': '30000', 'm2': '70000'}),
          'splitType': 'SHARE',
        },
      });
      await pump(tester, expenseId: 'e1');

      expect(find.text('Theo suất'), findsNothing);
      expect(find.widgetWithText(TextField, '30000'), findsOneWidget);
      expect(find.widgetWithText(TextField, '70000'), findsOneWidget);
    });

    testWidgets('khoản chia % đã đồng bộ (máy chủ không lưu % gốc) → mở dạng Tùy chỉnh, vẫn sửa và lưu được', (tester) async {
      await store.putAll(Boxes.expenses, {
        Boxes.itemKey('g1', 'e1'): {
          ...synced(),
          ...expenseJson('e1', 'Ăn trưa', amount: '100000', shares: {'m1': '30000', 'm2': '70000'}),
          'splitType': 'PERCENTAGE',
        },
      });
      await pump(tester, expenseId: 'e1');

      expect(find.widgetWithText(TextField, '30000'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'Ăn tối');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lưu thay đổi'));
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pumpAndSettle();

      final op = (await outbox.pending('u1')).single;
      expect(op.body['title'], 'Ăn tối');
      expect(op.preview['shares'], [
        {'groupMemberId': 'm1', 'amount': '30000'},
        {'groupMemberId': 'm2', 'amount': '70000'},
      ]);
    });

    testWidgets('thay đổi trước đã gửi đi mà chưa rõ kết quả → không cho sửa tiếp, giữ form', (tester) async {
      await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): synced()});
      await outbox.enqueueUpdate(
          groupId: 'g1',
          ownerUserId: 'u1',
          base: synced(),
          body: {'title': 'A'},
          preview: {...synced(), 'title': 'A'},
          clientTimestamp: DateTime.utc(2026, 11, 10));
      await outbox.abortSend((await outbox.beginSend('u1'))!.localId);
      await pump(tester, expenseId: 'e1');

      // Chỉ xét ô nhập — chữ cái đầu trên avatar thành viên cũng có thể là "A".
      expect(find.widgetWithText(TextField, 'A'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'B');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lưu thay đổi'));
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pumpAndSettle();

      expect(find.text(OutboxEditRejected.awaitingServer), findsOneWidget);
      expect(find.text('Sửa khoản chi'), findsOneWidget);
    });

    testWidgets('nút Xóa với người tạo và khoản ACTIVE; xóa ngoại tuyến → thao tác DELETE', (tester) async {
      await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): synced()});
      await pump(tester, expenseId: 'e1');

      await tester.tap(find.byTooltip('Xóa khoản chi'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
      await tester.pumpAndSettle();

      expect((await outbox.pending('u1')).single.op, OutboxOp.deleteExpense);
      expect(find.text('Đã lưu, sẽ xóa khi có mạng'), findsOneWidget);
    });

    testWidgets('chạm ảnh hóa đơn thu nhỏ → mở ảnh toàn màn để phóng to', (tester) async {
      const url = 'https://res.cloudinary.com/x/receipt.jpg';
      await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): {...synced(), 'receiptUrl': url}});
      await pump(tester, expenseId: 'e1');

      final thumb = find.byWidgetPredicate((w) => w is Image && w.semanticLabel == 'Ảnh hóa đơn, chạm để phóng to');
      await tester.ensureVisible(thumb);
      await tester.tap(thumb);
      await tester.pumpAndSettle();

      final viewer = tester.widget<ReceiptViewer>(find.byType(ReceiptViewer));
      expect(viewer.image, isA<NetworkImage>().having((i) => i.url, 'url', url));
    });

    testWidgets('khoản LOCKED hoặc của người khác → không có nút Xóa', (tester) async {
      await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): synced(status: 'LOCKED')});
      await pump(tester, expenseId: 'e1');
      expect(find.byTooltip('Xóa khoản chi'), findsNothing);
    });

    testWidgets('gộp tay: hiện giá trị máy chủ, lấy giá trị đó, lưu → rebase lên bản máy chủ', (tester) async {
      final id = await outbox.enqueueUpdate(
          groupId: 'g1',
          ownerUserId: 'u1',
          base: synced(),
          body: {'title': 'Của tôi'},
          preview: {...synced(), 'title': 'Của tôi'},
          clientTimestamp: DateTime.utc(2026, 11, 10));
      await outbox.markConflict(id,
          reason: 'INVALID_SPLIT', status: 400, message: 'x', server: {...synced(), 'title': 'Máy chủ', 'version': 5});
      await pump(tester, conflictLocalId: id);

      expect(find.text('Máy chủ: Máy chủ'), findsOneWidget);
      await tester.tap(find.text('Lấy giá trị này').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expense-description-field')), 'ghi chú gộp');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lưu thay đổi'));
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pumpAndSettle();

      final op = (await outbox.pending('u1')).single;
      expect(op.conflict, isNull);
      expect(op.base!['version'], 5);
      expect(op.body, {'description': 'ghi chú gộp'});
    });

    testWidgets('tạo khoản bù: tiêu đề "Bù chênh lệch", số tiền chênh, lưu thành khoản chi mới', (tester) async {
      final id = await outbox.enqueueUpdate(
          groupId: 'g1',
          ownerUserId: 'u1',
          base: synced(),
          body: {
            'amount': '130000',
            'paidByMemberId': 'm1',
            'split': {
              'kind': 'EQUAL',
              'participants': ['m1', 'm2'],
            },
          },
          preview: {...synced(), 'amount': '130000'},
          clientTimestamp: DateTime.utc(2026, 11, 10));
      await outbox.markConflict(id, reason: 'EXPENSE_LOCKED', status: 400, message: 'x', server: synced(status: 'LOCKED'));
      await pump(tester, compensateLocalId: id);

      expect(find.text('Bù chênh lệch: Ăn trưa'), findsOneWidget);
      expect(find.text('30000'), findsOneWidget);
      await tester.ensureVisible(find.text('Lưu khoản chi'));
      await tester.tap(find.text('Lưu khoản chi'));
      await tester.pumpAndSettle();

      expect((await outbox.pending('u1')).where((o) => o.op == OutboxOp.createExpense), hasLength(1));
    });
  });

  group('Danh mục khoản chi', () {
    final withCategories = [
      groupCategoriesProvider('g1').overrideWith((ref) async => const [
            ExpenseCategory(id: 'c1', name: 'Tiền nhà'),
            ExpenseCategory(id: 'c2', name: 'Ăn uống'),
          ]),
    ];

    Future<void> pick(WidgetTester tester, String label) async {
      await tester.ensureVisible(find.byKey(const Key('expense-category-field')));
      await tester.tap(find.byKey(const Key('expense-category-field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    final noCategories = [groupCategoriesProvider('g1').overrideWith((ref) async => const <ExpenseCategory>[])];

    testWidgets('thành viên, nhóm chưa có danh mục → không hiện gì về danh mục', (tester) async {
      await store.putAll(Boxes.groups, {
        Boxes.detailKey('g1'): {...groupDetail(members: _members).toJson(), 'myRole': 'MEMBER'},
      });
      await pump(tester, extra: noCategories);
      expect(find.byKey(const Key('expense-category-field')), findsNothing);
      expect(find.byKey(const Key('expense-category-manage')), findsNothing);
    });

    testWidgets('trưởng nhóm, chưa có danh mục → nút "Tạo danh mục" mở bảng quản lý', (tester) async {
      await pump(tester, extra: noCategories);
      expect(find.byKey(const Key('expense-category-field')), findsNothing);

      await tester.ensureVisible(find.text('Tạo danh mục'));
      await tester.tap(find.text('Tạo danh mục'));
      await tester.pumpAndSettle();
      expect(find.text('Danh mục khoản chi'), findsOneWidget);
    });

    testWidgets('trưởng nhóm, đã có danh mục → ô chọn kèm nút "Quản lý"', (tester) async {
      await pump(tester, extra: withCategories);
      expect(find.byKey(const Key('expense-category-field')), findsOneWidget);
      expect(find.text('Quản lý'), findsOneWidget);
    });

    testWidgets('chọn danh mục khi tạo → body gửi category, bản xem trước có categoryId', (tester) async {
      await pump(tester, extra: withCategories);
      await pick(tester, 'Tiền nhà');
      await fillAndSave(tester);

      final op = (await outbox.pending('u1')).single;
      expect(op.body['category'], 'c1');
      expect(op.preview['categoryId'], 'c1');
    });

    testWidgets('không chọn → không gửi category', (tester) async {
      await pump(tester, extra: withCategories);
      await fillAndSave(tester);
      expect((await outbox.pending('u1')).single.body.containsKey('category'), isFalse);
    });

    testWidgets('sửa khoản đã có danh mục, bỏ danh mục → UPDATE chỉ gửi category: null', (tester) async {
      await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): {...synced(), 'categoryId': 'c1'}});
      await pump(tester, expenseId: 'e1', extra: withCategories);

      expect(find.text('Tiền nhà'), findsOneWidget);
      await pick(tester, 'Không có danh mục');
      await tester.ensureVisible(find.text('Lưu thay đổi'));
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pumpAndSettle();

      expect((await outbox.pending('u1')).single.body, {'category': null});
    });
  });
}
