import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_finance.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/cache/sync_api.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/features/balances/data/balances_service.dart';
import 'package:group_expense/features/balances/presentation/settlement_plan_screen.dart';
import 'package:group_expense/features/balances/presentation/settlement_providers.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

import '../../support/in_memory_local_store.dart';

GroupDetail detail() => GroupDetail(
      id: 'g1',
      name: 'Nhóm',
      avatarUrl: null,
      status: 'ACTIVE',
      myRole: 'OWNER',
      joinApproval: 'AUTO',
      members: [
        GroupMember(id: 'me', userId: 'u-me', displayName: 'Tôi', avatarUrl: null, role: 'OWNER', joinedAt: DateTime(2026)),
        GroupMember(id: 'b', userId: 'u-b', displayName: 'Bình', avatarUrl: null, role: 'MEMBER', joinedAt: DateTime(2026)),
      ],
    );

GroupFinanceSummary finance(Map<String, String> balances) => GroupFinanceSummary(
      totalSpent: '0',
      expenseCount: 0,
      latestSpentAt: null,
      balances: balances,
      memberIdByUserId: const {'u-me': 'me', 'u-b': 'b'},
      synced: true,
    );

class _FakeProfile extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u-me', name: 'Tôi', email: 'me@x');
}

class _NoNetworkSyncEngine extends GroupSyncEngine {
  _NoNetworkSyncEngine()
      : super(store: InMemoryLocalStore(), syncApi: SyncApi(dio: Dio()), groups: GroupsService(dio: Dio()));

  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async {}
}

class _RecordingBalancesService extends BalancesService {
  _RecordingBalancesService() : super(dio: Dio());

  final calls = <String>[];

  @override
  Future<void> createRequest(String groupId, {required String toMemberId, required String amount}) async {
    calls.add('request $toMemberId $amount');
  }
}

List<Override> _overrides({
  required GroupFinanceSummary summary,
  required BalancesService service,
}) =>
    [
      balancesServiceProvider.overrideWithValue(service),
      groupFinanceProvider('g1').overrideWith((ref) => Stream.value(summary)),
      openSettlementsProvider('g1').overrideWith((ref) => Stream.value(const <CachedSettlement>[])),
      suggestionsProvider('g1').overrideWith((ref) async => const <SettlementSuggestionItem>[]),
      groupSyncEngineProvider.overrideWithValue(_NoNetworkSyncEngine()),
      userProfileNotifierProvider.overrideWith(() => _FakeProfile()),
    ];

void main() {
  testWidgets('nút gửi yêu cầu bị vô hiệu khi vượt trần min(hai số dư)', (tester) async {
    final service = _RecordingBalancesService();
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(
        summary: finance({'me': '30000', 'b': '-50000'}),
        service: service,
      ),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tạo yêu cầu thanh toán'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bình'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('amount')), '40000');
    await tester.pump();

    expect(find.textContaining('Vượt mức tối đa'), findsOneWidget);
    final send = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Gửi yêu cầu'));
    expect(send.onPressed, isNull);
    expect(service.calls, isEmpty);
  });

  testWidgets('nhóm cân bằng hiện trạng thái rỗng, không hiện gợi ý', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(
        summary: finance({'me': '0', 'b': '0'}),
        service: _RecordingBalancesService(),
      ),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Nhóm đã cân bằng'), findsOneWidget);
    expect(find.text('Gợi ý của hệ thống'), findsNothing);
  });

  testWidgets('chọn người nợ và số tiền trong trần thì nút gửi bật', (tester) async {
    final service = _RecordingBalancesService();
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(summary: finance({'me': '50000', 'b': '-50000'}), service: service),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tạo yêu cầu thanh toán'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bình'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('amount')), '30000');
    await tester.pump();

    final send = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Gửi yêu cầu'));
    expect(send.onPressed, isNotNull);
    expect(find.text('Chọn người cần trả'), findsNothing);
  });

  testWidgets('chưa chọn người nợ thì nút tắt và có lý do hiện ra', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(summary: finance({'me': '50000', 'b': '-50000'}), service: _RecordingBalancesService()),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tạo yêu cầu thanh toán'));
    await tester.pumpAndSettle();

    final send = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Gửi yêu cầu'));
    expect(send.onPressed, isNull);
    expect(find.text('Chọn người cần trả'), findsOneWidget);
  });

  testWidgets('danh sách người trả hiện số nợ và đánh dấu người đã chọn', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(summary: finance({'me': '50000', 'b': '-50000'}), service: _RecordingBalancesService()),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tạo yêu cầu thanh toán'));
    await tester.pumpAndSettle();

    expect(find.text('NGƯỜI TRẢ'), findsOneWidget);
    expect(find.text('50k'), findsOneWidget);
    expect(find.byIcon(Icons.circle_outlined), findsOneWidget);

    await tester.tap(find.byKey(const Key('debtor-b')));
    await tester.pump();

    expect(find.byIcon(Icons.check_circle), findsOneWidget);
  });

  testWidgets('không ai đang nợ nhóm thì hiện lý do thay vì nút tắt im lặng', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(summary: finance({'me': '50000', 'b': '50000'}), service: _RecordingBalancesService()),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tạo yêu cầu thanh toán'));
    await tester.pumpAndSettle();

    expect(find.text('Không có thành viên nào đang nợ nhóm'), findsOneWidget);
  });
}
