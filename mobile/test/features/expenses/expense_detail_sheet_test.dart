import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/features/expenses/data/expenses_service.dart';
import 'package:group_expense/features/expenses/presentation/expense_detail_sheet.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

class _FakeExpenses extends ExpensesService {
  _FakeExpenses() : super(dio: Dio());
  final calls = <String>[];

  @override
  Future<void> approveExpense(String expenseId) async => calls.add('approve:$expenseId');

  @override
  Future<void> rejectExpense(String expenseId, String reason) async => calls.add('reject:$expenseId:$reason');
}

class _RecordingEngine extends GroupSyncEngine {
  _RecordingEngine() : super(store: InMemoryLocalStore(), syncApi: FakeSyncApi(), groups: FakeGroupsService());
  final refreshed = <String>[];

  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async => refreshed.add(groupId);
}

class _Online extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.online;
}

class _DeviceOnline extends DeviceOnlineNotifier {
  @override
  bool build() => true;
}

final _group = groupDetail(members: [
  GroupMember(id: 'a', userId: 'u-a', displayName: 'An', avatarUrl: null, role: 'OWNER', joinedAt: DateTime(2026)),
  GroupMember(id: 'b', userId: 'u-b', displayName: 'Bình', avatarUrl: null, role: 'MEMBER', joinedAt: DateTime(2026)),
]);

CachedExpense _pending() => CachedExpense.fromJson({
      'id': 'e1',
      'title': 'Ăn trưa',
      'amount': '90000',
      'paidByMemberId': 'a',
      'createdByUserId': 'u-a',
      'spentAt': '2026-12-11T00:00:00.000Z',
      'status': 'PENDING_APPROVAL',
      'shares': [
        {'groupMemberId': 'a', 'amount': '45000'},
        {'groupMemberId': 'b', 'amount': '45000'},
      ],
      'approvals': [
        {'memberId': 'a', 'decision': 'APPROVED'},
        {'memberId': 'b', 'decision': 'PENDING'},
      ],
    });

Future<(_FakeExpenses, _RecordingEngine)> _pump(WidgetTester tester, {required String myMemberId}) async {
  final service = _FakeExpenses();
  final engine = _RecordingEngine();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      expensesServiceProvider.overrideWithValue(service),
      groupSyncEngineProvider.overrideWithValue(engine),
      networkStatusProvider.overrideWith(_Online.new),
      deviceOnlineProvider.overrideWith(_DeviceOnline.new),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showExpenseDetailSheet(context, group: _group, expense: _pending(), myMemberId: myMemberId),
            child: const Text('mở'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('mở'));
  await tester.pumpAndSettle();
  return (service, engine);
}

void main() {
  testWidgets('người cần đồng thuận bấm Đồng thuận → gọi API, đồng bộ lại nhóm', (tester) async {
    final (service, engine) = await _pump(tester, myMemberId: 'b');
    expect(find.text('Chờ đồng thuận'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Đồng thuận'));
    await tester.pumpAndSettle();

    expect(service.calls, ['approve:e1']);
    expect(engine.refreshed, ['g1']);
  });

  testWidgets('Không đồng thuận: lý do trống không gửi được; nhập lý do → gửi kèm lý do', (tester) async {
    final (service, _) = await _pump(tester, myMemberId: 'b');

    await tester.tap(find.widgetWithText(OutlinedButton, 'Không đồng thuận'));
    await tester.pumpAndSettle();
    final send = find.widgetWithText(FilledButton, 'Gửi');
    expect(tester.widget<FilledButton>(send).onPressed, isNull);

    await tester.enterText(find.byKey(const Key('reject-reason-field')), '  Tôi không ăn ');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(service.calls, ['reject:e1:Tôi không ăn']);
  });

  testWidgets('người tạo đã đồng thuận sẵn thấy trạng thái từng người, không có nút trả lời', (tester) async {
    await _pump(tester, myMemberId: 'a');
    expect(find.text('Đã đồng thuận'), findsOneWidget);
    expect(find.text('Chưa trả lời'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Đồng thuận'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Không đồng thuận'), findsNothing);
  });
}
