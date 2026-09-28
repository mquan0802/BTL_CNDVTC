import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/presentation/transfer_ownership_sheet.dart';

class FakeGroupsService implements GroupsService {
  final transfers = <String>[];
  bool shouldFail = false;

  @override
  Future<void> transferOwnership(String groupId, String toMemberId) async {
    if (shouldFail) throw Exception('boom');
    transfers.add(toMemberId);
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

GroupMember _makeMember(
  String id, {
  String role = 'MEMBER',
  String displayName = '',
  DateTime? joinedAt,
}) {
  return GroupMember(
    id: id,
    userId: 'user-$id',
    displayName: displayName.isEmpty ? 'Người $id' : displayName,
    avatarUrl: null,
    role: role,
    joinedAt: joinedAt ?? DateTime(2026, 1, 1),
  );
}

GroupDetail _makeDetail({required List<GroupMember> members}) {
  return GroupDetail(
    id: 'group-1',
    name: 'Chuyến đi Đà Lạt',
    avatarUrl: null,
    status: 'ACTIVE',
    myRole: 'OWNER',
    joinApproval: 'REQUIRED',
    members: members,
  );
}

void main() {
  late FakeGroupsService fake;
  var transferredCount = 0;

  setUp(() {
    fake = FakeGroupsService();
    transferredCount = 0;
  });

  Future<void> pumpSheet(WidgetTester tester, {required GroupDetail group}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [groupsServiceProvider.overrideWithValue(fake)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showTransferOwnershipSheet(
                  context,
                  group: group,
                  onTransferred: () => transferredCount++,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  final twoMembers = [
    _makeMember('m1', role: 'OWNER', displayName: 'Chủ nhóm'),
    _makeMember('m2', displayName: 'Bình', joinedAt: DateTime(2026, 2, 3)),
  ];

  testWidgets('hiện tiêu đề, bước 1/2 và ô tìm kiếm', (tester) async {
    await pumpSheet(tester, group: _makeDetail(members: twoMembers));

    expect(find.text('Chuyển quyền trưởng nhóm'), findsOneWidget);
    expect(find.text('BƯỚC 1/2'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('chỉ liệt kê thành viên khác kèm ngày tham gia, không có chính chủ nhóm', (tester) async {
    await pumpSheet(tester, group: _makeDetail(members: twoMembers));

    expect(find.text('Chủ nhóm'), findsNothing);
    expect(find.text('Bình'), findsOneWidget);
    expect(find.textContaining('Tham gia từ 03/02/2026'), findsOneWidget);
    expect(find.text('THÀNH VIÊN (1)'), findsOneWidget);
  });

  testWidgets('không còn ai để chuyển thì báo rõ', (tester) async {
    await pumpSheet(tester, group: _makeDetail(members: [_makeMember('m1', role: 'OWNER')]));

    expect(find.text('Nhóm chưa có thành viên nào khác để chuyển quyền'), findsOneWidget);
  });

  testWidgets('gõ tìm kiếm lọc đúng theo tên', (tester) async {
    await pumpSheet(
      tester,
      group: _makeDetail(
        members: [
          _makeMember('m1', role: 'OWNER'),
          _makeMember('m2', displayName: 'Bình'),
          _makeMember('m3', displayName: 'Hoài'),
        ],
      ),
    );

    await tester.enterText(find.byType(TextField), 'hoà');
    await tester.pumpAndSettle();

    expect(find.text('Bình'), findsNothing);
    expect(find.text('Hoài'), findsOneWidget);
    expect(find.text('THÀNH VIÊN (1)'), findsOneWidget);
  });

  testWidgets('nút tiếp tục bị vô hiệu khi chưa chọn ai', (tester) async {
    await pumpSheet(tester, group: _makeDetail(members: twoMembers));

    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Tiếp tục chuyển quyền'));
    expect(button.onPressed, isNull);
  });

  testWidgets('chọn thành viên rồi bấm tiếp tục mới hiện dialog xác nhận', (tester) async {
    await pumpSheet(tester, group: _makeDetail(members: twoMembers));

    await tester.tap(find.text('Bình'));
    await tester.pumpAndSettle();
    expect(find.text('Chuyển quyền trưởng nhóm?'), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, 'Tiếp tục chuyển quyền'));
    await tester.pumpAndSettle();

    expect(find.text('Chuyển quyền trưởng nhóm?'), findsOneWidget);
    expect(find.textContaining('Bình sẽ trở thành trưởng nhóm mới'), findsOneWidget);
  });

  testWidgets('xác nhận thì gọi transferOwnership với đúng id và báo cho parent', (tester) async {
    await pumpSheet(tester, group: _makeDetail(members: twoMembers));

    await tester.tap(find.text('Bình'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Tiếp tục chuyển quyền'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Chuyển quyền'));
    await tester.pumpAndSettle();

    expect(fake.transfers, ['m2']);
    expect(transferredCount, 1);
  });

  testWidgets('hủy xác nhận thì không gọi API và vẫn ở bước chọn', (tester) async {
    await pumpSheet(tester, group: _makeDetail(members: twoMembers));

    await tester.tap(find.text('Bình'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Tiếp tục chuyển quyền'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    expect(fake.transfers, isEmpty);
    expect(transferredCount, 0);
    expect(find.text('THÀNH VIÊN (1)'), findsOneWidget);
  });
}
