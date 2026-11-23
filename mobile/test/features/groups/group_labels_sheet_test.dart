import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/presentation/create_group_screen.dart';
import 'package:group_expense/features/groups/presentation/group_labels_sheet.dart';

class _FakeLabels implements GroupsService {
  final labels = <GroupLabel>[const GroupLabel(id: 'l1', title: 'Du lịch', color: '#3B82F6')];
  final calls = <String>[];

  @override
  Future<List<GroupLabel>> listLabels() async => List.of(labels);

  @override
  Future<GroupLabel> createLabel(String title, {String? color}) async {
    if (labels.any((l) => l.title == title)) {
      throw DioException(
        requestOptions: RequestOptions(path: '/labels'),
        error: ApiException(statusCode: 409, errorCode: 'CONFLICT', message: 'Bạn đã có nhãn cùng tên'),
      );
    }
    final label = GroupLabel(id: 'l${labels.length + 1}', title: title, color: color);
    labels.add(label);
    calls.add('create $title $color');
    return label;
  }

  @override
  Future<GroupDetail> createGroup(String name) async {
    calls.add('group $name');
    return GroupDetail(
        id: 'g9', name: name, avatarUrl: null, status: 'ACTIVE', myRole: 'OWNER', joinApproval: 'AUTO', members: const []);
  }

  @override
  Future<void> deleteLabel(String labelId) async {
    labels.removeWhere((l) => l.id == labelId);
    calls.add('delete $labelId');
  }

  @override
  Future<void> addLabelToGroup(String groupId, String labelId) async => calls.add('add $groupId $labelId');

  @override
  Future<void> removeLabelFromGroup(String groupId, String labelId) async => calls.add('remove $groupId $labelId');

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingEngine implements GroupSyncEngine {
  int syncs = 0;

  @override
  Future<void> syncMyGroups({bool force = false}) async => syncs++;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeLabels service;
  late _CountingEngine engine;

  setUp(() {
    service = _FakeLabels();
    engine = _CountingEngine();
  });

  Future<void> pumpAndOpen(
    WidgetTester tester, {
    ConnectivityState connectivity = ConnectivityState.online,
    Future<void> Function(BuildContext context)? open,
    List<GroupLabel> attached = const [],
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        groupsServiceProvider.overrideWithValue(service),
        groupSyncEngineProvider.overrideWithValue(engine),
        connectivityStateProvider.overrideWithValue(connectivity),
        myGroupsProvider.overrideWith((ref) => Stream.value([
              GroupSummary(
                  id: 'g1', name: 'Đà Lạt', avatarUrl: null, status: 'ACTIVE', myRole: 'MEMBER', labels: attached),
            ])),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => (open ?? (c) => showGroupLabelsSheet(c, 'g1'))(context),
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  Checkbox checkbox(WidgetTester tester, String labelId) => tester.widget<Checkbox>(
      find.descendant(of: find.byKey(Key('label-$labelId')), matching: find.byType(Checkbox)));

  Finder saveButton() => find.byKey(const Key('save-labels'));

  testWidgets('trong nhóm: tick chưa gọi API; bấm Lưu mới gắn, đóng bảng và đồng bộ lại', (tester) async {
    await pumpAndOpen(tester);
    expect(checkbox(tester, 'l1').value, isFalse);
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull); // chưa đổi gì

    await tester.tap(find.text('Du lịch'));
    await tester.pumpAndSettle();
    expect(checkbox(tester, 'l1').value, isTrue);
    expect(service.calls, isEmpty);

    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    expect(service.calls, ['add g1 l1']);
    expect(find.text('Nhãn của nhóm này'), findsNothing); // bảng đã đóng
    expect(engine.syncs, 1);
  });

  testWidgets('trong nhóm: bỏ tick + Lưu chỉ gỡ nhãn khỏi nhóm này, không xóa hẳn nhãn; không có nút xóa', (tester) async {
    await pumpAndOpen(tester, attached: const [GroupLabel(id: 'l1', title: 'Du lịch', color: '#3B82F6')]);
    expect(checkbox(tester, 'l1').value, isTrue);
    expect(find.byTooltip('Xóa hẳn nhãn'), findsNothing);

    await tester.tap(find.text('Du lịch'));
    await tester.pumpAndSettle();
    await tester.tap(saveButton());
    await tester.pumpAndSettle();

    expect(service.calls, ['remove g1 l1']);
    expect(service.labels.map((l) => l.id), ['l1']); // nhãn vẫn còn
  });

  testWidgets('trong nhóm: đóng bảng không Lưu → không gọi API, không đồng bộ', (tester) async {
    await pumpAndOpen(tester);
    await tester.tap(find.text('Du lịch'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10)); // chạm nền để đóng bảng
    await tester.pumpAndSettle();

    expect(service.calls, isEmpty);
    expect(engine.syncs, 0);
  });

  testWidgets('trong nhóm: tạo nhãn mới (màu đã chọn) được tick sẵn, Lưu mới gắn; trùng tên báo dưới ô nhập',
      (tester) async {
    await pumpAndOpen(tester);

    await tester.enterText(find.byKey(const Key('new-label-title')), '  Phòng trọ ');
    await tester.tap(find.byKey(const Key('label-color-#10B981')));
    await tester.pump();
    await tester.tap(find.text('Tạo nhãn'));
    await tester.pumpAndSettle();
    expect(service.calls, ['create Phòng trọ #10B981']);
    expect(checkbox(tester, 'l2').value, isTrue);

    await tester.enterText(find.byKey(const Key('new-label-title')), 'Du lịch');
    await tester.pump();
    await tester.tap(find.text('Tạo nhãn'));
    await tester.pumpAndSettle();
    expect(find.text('Bạn đã có nhãn cùng tên'), findsOneWidget);

    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    expect(service.calls, ['create Phòng trọ #10B981', 'add g1 l2']);
  });

  testWidgets('quản lý nhãn: xóa hẳn nhãn phải xác nhận', (tester) async {
    await pumpAndOpen(tester, open: showManageLabelsSheet);

    await tester.tap(find.byTooltip('Xóa hẳn nhãn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);

    await tester.tap(find.byTooltip('Xóa hẳn nhãn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa'));
    await tester.pumpAndSettle();
    expect(service.calls, ['delete l1']);
    expect(find.text('Du lịch'), findsNothing);
  });

  testWidgets('ngoại tuyến: báo cần mạng, không có ô tạo nhãn', (tester) async {
    await pumpAndOpen(tester, connectivity: ConnectivityState.deviceOffline);

    expect(find.text('Cần kết nối mạng để sửa nhãn'), findsOneWidget);
    expect(find.byKey(const Key('new-label-title')), findsNothing);
  });

  testWidgets('quản lý nhãn không cần nhóm: không có ô tick, "Tạo nhãn" không gắn vào đâu', (tester) async {
    await pumpAndOpen(tester, open: showManageLabelsSheet);

    expect(find.text('Quản lý nhãn'), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);

    await tester.enterText(find.byKey(const Key('new-label-title')), 'Ăn uống');
    await tester.pump();
    await tester.tap(find.text('Tạo nhãn'));
    await tester.pumpAndSettle();

    expect(service.calls, ['create Ăn uống #EF4444']);
    expect(find.text('Ăn uống'), findsOneWidget);
  });

  testWidgets('tạo nhóm: "Loại nhóm" chọn từ nhãn, tạo xong gắn luôn nhãn vào nhóm mới', (tester) async {
    await pumpAndOpen(tester, open: showCreateGroupSheet);

    expect(find.text('Không gắn nhãn'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Đà Lạt 2026');
    await tester.tap(find.text('Không gắn nhãn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Du lịch').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Tạo nhóm'));
    await tester.pumpAndSettle();

    expect(service.calls, ['group Đà Lạt 2026', 'add g9 l1']);
  });

  testWidgets('tạo nhóm không chọn nhãn → không gọi gắn nhãn', (tester) async {
    await pumpAndOpen(tester, open: showCreateGroupSheet);

    await tester.enterText(find.byType(TextFormField), 'Phòng trọ');
    await tester.tap(find.widgetWithText(FilledButton, 'Tạo nhóm'));
    await tester.pumpAndSettle();

    expect(service.calls, ['group Phòng trọ']);
  });
}
