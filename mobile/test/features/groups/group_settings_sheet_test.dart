import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/presentation/group_settings_sheet.dart';

class FakeGroupsService implements GroupsService {
  final updates = <String>[];
  bool shouldFail = false;

  @override
  Future<String> updateSettings(String groupId, {required String joinApproval}) async {
    if (shouldFail) throw Exception('boom');
    updates.add(joinApproval);
    return joinApproval;
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

GroupDetail _makeDetail({String joinApproval = 'REQUIRED'}) {
  return GroupDetail(
    id: 'group-1',
    name: 'Chuyến đi Đà Lạt',
    avatarUrl: null,
    status: 'ACTIVE',
    myRole: 'OWNER',
    joinApproval: joinApproval,
    members: const [],
  );
}

void main() {
  late FakeGroupsService fake;
  var changedCount = 0;

  setUp(() {
    fake = FakeGroupsService();
    changedCount = 0;
  });

  Future<void> pumpSheet(WidgetTester tester, {String joinApproval = 'REQUIRED'}) async {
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
                onPressed: () => showGroupSettingsSheet(
                  context,
                  _makeDetail(joinApproval: joinApproval),
                  onGroupChanged: () => changedCount++,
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

  testWidgets('công tắc phản ánh đúng cấu hình hiện tại của nhóm', (tester) async {
    await pumpSheet(tester, joinApproval: 'AUTO');

    final switchWidget = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(switchWidget.value, isFalse);
  });

  testWidgets('gạt công tắc gửi joinApproval AUTO và báo cho parent', (tester) async {
    await pumpSheet(tester, joinApproval: 'REQUIRED');

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(fake.updates, ['AUTO']);
    expect(changedCount, 1);
  });

  testWidgets('lưu thất bại thì công tắc trả lại trạng thái cũ và báo lỗi', (tester) async {
    fake.shouldFail = true;
    await pumpSheet(tester, joinApproval: 'REQUIRED');

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    final switchWidget = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(switchWidget.value, isTrue);
    expect(changedCount, 0);
  });
}
