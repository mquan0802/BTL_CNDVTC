import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/features/groups/data/group_invites_service.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/presentation/group_settings_sheet.dart';

class FakeGroupsService implements GroupsService {
  final updates = <String>[];
  final leftGroupIds = <String>[];
  bool shouldFailUpdate = false;
  bool shouldFailLeave = false;

  @override
  Future<String> updateSettings(String groupId, {required String joinApproval}) async {
    if (shouldFailUpdate) throw Exception('boom');
    updates.add(joinApproval);
    return joinApproval;
  }

  @override
  Future<void> leaveGroup(String groupId) async {
    if (shouldFailLeave) throw Exception('còn nợ');
    leftGroupIds.add(groupId);
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeGroupInvitesService implements GroupInvitesService {
  @override
  Future<InviteLink> getInviteLink(String groupId) async =>
      const InviteLink(token: 'tok', deepLink: 'group_expense://group-invite/tok', expiresAt: null);

  @override
  Future<List<QrInvite>> listQrInvites(String groupId) async => [];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

GroupMember _makeMember(String id, {String role = 'MEMBER'}) {
  return GroupMember(
    id: id,
    userId: 'user-$id',
    displayName: 'Người $id',
    avatarUrl: null,
    role: role,
    joinedAt: DateTime(2026, 1, 1),
  );
}

GroupDetail _makeDetail({
  String myRole = 'OWNER',
  String joinApproval = 'REQUIRED',
  List<GroupMember> members = const [],
}) {
  return GroupDetail(
    id: 'group-1',
    name: 'Chuyến đi Đà Lạt',
    avatarUrl: null,
    status: 'ACTIVE',
    myRole: myRole,
    joinApproval: joinApproval,
    members: members,
  );
}

void main() {
  late FakeGroupsService fake;
  var changedCount = 0;
  var leftCount = 0;

  setUp(() {
    fake = FakeGroupsService();
    changedCount = 0;
    leftCount = 0;
  });

  Future<void> pumpSheet(
    WidgetTester tester, {
    required GroupDetail detail,
    ConnectivityState connectivity = ConnectivityState.online,
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          groupsServiceProvider.overrideWithValue(fake),
          groupInvitesServiceProvider.overrideWithValue(FakeGroupInvitesService()),
          connectivityStateProvider.overrideWithValue(connectivity),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showGroupSettingsSheet(
                  context,
                  detail,
                  onGroupChanged: () => changedCount++,
                  onGroupLeft: () => leftCount++,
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

  Future<void> confirmLeave(WidgetTester tester) async {
    await tester.tap(find.text('Rời nhóm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rời nhóm').last);
    await tester.pumpAndSettle();
  }

  testWidgets('công tắc phản ánh đúng cấu hình hiện tại của nhóm', (tester) async {
    await pumpSheet(tester, detail: _makeDetail(joinApproval: 'AUTO'));

    final switchWidget = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(switchWidget.value, isFalse);
  });

  testWidgets('gạt công tắc gửi joinApproval AUTO và báo cho parent', (tester) async {
    await pumpSheet(tester, detail: _makeDetail(joinApproval: 'REQUIRED'));

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(fake.updates, ['AUTO']);
    expect(changedCount, 1);
  });

  testWidgets('lưu thất bại thì công tắc trả lại trạng thái cũ và báo lỗi', (tester) async {
    fake.shouldFailUpdate = true;
    await pumpSheet(tester, detail: _makeDetail(joinApproval: 'REQUIRED'));

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    final switchWidget = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(switchWidget.value, isTrue);
    expect(changedCount, 0);
  });

  testWidgets('OWNER thấy đủ mục: duyệt yêu cầu, thêm thành viên, link nhóm, lịch định kỳ, chuyển quyền, rời nhóm', (tester) async {
    await pumpSheet(tester, detail: _makeDetail(members: [_makeMember('m1', role: 'OWNER'), _makeMember('m2')]));

    expect(find.text('Lịch định kỳ'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsOneWidget);
    expect(find.text('Thêm thành viên'), findsOneWidget);
    expect(find.text('Link nhóm'), findsOneWidget);
    expect(find.text('Chuyển quyền trưởng nhóm'), findsOneWidget);
    expect(find.text('Rời nhóm'), findsOneWidget);
  });

  testWidgets('MEMBER chỉ thấy Link nhóm, Lịch định kỳ (chỉ xem) và Rời nhóm', (tester) async {
    await pumpSheet(tester, detail: _makeDetail(myRole: 'MEMBER', members: [_makeMember('m0', role: 'OWNER')]));

    expect(find.text('Lịch định kỳ'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.text('Thêm thành viên'), findsNothing);
    expect(find.text('Chuyển quyền trưởng nhóm'), findsNothing);
    expect(find.text('Link nhóm'), findsOneWidget);
    expect(find.text('Rời nhóm'), findsOneWidget);
  });

  testWidgets('MEMBER xác nhận rời nhóm thì gọi leaveGroup và báo cho parent', (tester) async {
    await pumpSheet(tester, detail: _makeDetail(myRole: 'MEMBER', members: [_makeMember('m0', role: 'OWNER')]));

    await confirmLeave(tester);

    expect(fake.leftGroupIds, ['group-1']);
    expect(leftCount, 1);
  });

  testWidgets('OWNER còn thành viên khác bấm rời nhóm thì bị chặn ở client, không gọi API', (tester) async {
    await pumpSheet(tester, detail: _makeDetail(members: [_makeMember('m1', role: 'OWNER'), _makeMember('m2')]));

    await confirmLeave(tester);

    expect(fake.leftGroupIds, isEmpty);
    expect(leftCount, 0);
    expect(find.textContaining('chuyển quyền'), findsOneWidget);
  });

  // QT-25: mời thành viên, rời nhóm, chuyển quyền… phụ thuộc trạng thái toàn nhóm tại thời
  // điểm thực, nên khóa sẵn khi không kết nối được — không để bấm rồi mới báo lỗi.
  group('QT-25: khóa thao tác quản lý nhóm khi không kết nối được', () {
    const managed = ['Thêm thành viên', 'Link nhóm', 'Chuyển quyền trưởng nhóm', 'Rời nhóm'];

    bool tileEnabled(WidgetTester tester, String title) =>
        tester.widget<ListTile>(find.ancestor(of: find.text(title), matching: find.byType(ListTile))).enabled;

    testWidgets('máy mất mạng: mọi mục quản lý và công tắc bị khóa, kèm lý do', (tester) async {
      await pumpSheet(
        tester,
        detail: _makeDetail(members: [_makeMember('m1', role: 'OWNER'), _makeMember('m2')]),
        connectivity: ConnectivityState.deviceOffline,
      );

      for (final title in managed) {
        expect(tileEnabled(tester, title), isFalse, reason: title);
      }
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged, isNull);
      expect(find.text('Cần có mạng để quản lý nhóm'), findsOneWidget);
    });

    testWidgets('máy chủ không phản hồi: cũng khóa, nhưng báo đúng lý do', (tester) async {
      await pumpSheet(
        tester,
        detail: _makeDetail(members: [_makeMember('m1', role: 'OWNER'), _makeMember('m2')]),
        connectivity: ConnectivityState.serverDown,
      );

      for (final title in managed) {
        expect(tileEnabled(tester, title), isFalse, reason: title);
      }
      expect(find.text('Không kết nối được máy chủ. Vui lòng thử lại sau.'), findsOneWidget);
      expect(find.text('Cần có mạng để quản lý nhóm'), findsNothing);
    });

    testWidgets('mất mạng: bấm Rời nhóm không gọi API', (tester) async {
      await pumpSheet(
        tester,
        detail: _makeDetail(myRole: 'MEMBER', members: [_makeMember('m0', role: 'OWNER')]),
        connectivity: ConnectivityState.deviceOffline,
      );

      await tester.tap(find.text('Rời nhóm'));
      await tester.pumpAndSettle();

      expect(find.text('Rời nhóm?'), findsNothing);
      expect(fake.leftGroupIds, isEmpty);
    });

    testWidgets('mất mạng: Lịch định kỳ vẫn mở được (không thuộc QT-25)', (tester) async {
      await pumpSheet(
        tester,
        detail: _makeDetail(members: [_makeMember('m1', role: 'OWNER')]),
        connectivity: ConnectivityState.deviceOffline,
      );

      expect(tileEnabled(tester, 'Lịch định kỳ'), isTrue);
    });

    testWidgets('có mạng: không hiện dòng lý do', (tester) async {
      await pumpSheet(tester, detail: _makeDetail(members: [_makeMember('m1', role: 'OWNER')]));

      expect(find.text('Cần có mạng để quản lý nhóm'), findsNothing);
      expect(tileEnabled(tester, 'Rời nhóm'), isTrue);
    });
  });

  testWidgets('OWNER một mình trong nhóm rời nhóm thì gọi leaveGroup', (tester) async {
    await pumpSheet(tester, detail: _makeDetail(members: [_makeMember('m1', role: 'OWNER')]));

    await confirmLeave(tester);

    expect(fake.leftGroupIds, ['group-1']);
    expect(leftCount, 1);
  });
}
