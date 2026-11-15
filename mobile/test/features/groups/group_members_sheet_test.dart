import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/cache/sync_api.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/presentation/group_members_sheet.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

import '../../support/in_memory_local_store.dart';

class _FakeGroups extends GroupsService {
  _FakeGroups() : super(dio: Dio());

  final removed = <String>[];
  Object? error;

  @override
  Future<void> removeMember(String groupId, String memberId) async {
    if (error != null) throw error!;
    removed.add(memberId);
  }
}

class _CountingSyncEngine extends GroupSyncEngine {
  _CountingSyncEngine()
      : super(store: InMemoryLocalStore(), syncApi: SyncApi(dio: Dio()), groups: GroupsService(dio: Dio()));

  int refreshes = 0;

  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async => refreshes++;
}

class _Me extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u1', name: 'An', email: 'an@x');
}

GroupDetail _group({String myRole = 'OWNER'}) => GroupDetail(
      id: 'g1',
      name: 'Đà Lạt',
      avatarUrl: null,
      status: 'ACTIVE',
      myRole: myRole,
      joinApproval: 'AUTO',
      members: [
        GroupMember(
            id: 'm2', userId: 'u2', displayName: 'Bình', avatarUrl: null, role: 'MEMBER', joinedAt: DateTime(2026, 2)),
        GroupMember(
            id: 'm1', userId: 'u1', displayName: 'An', avatarUrl: null, role: 'OWNER', joinedAt: DateTime(2026, 1)),
        GroupMember(
            id: 'm3', userId: 'u3', displayName: 'Chi', avatarUrl: null, role: 'MEMBER', joinedAt: DateTime(2026, 3)),
      ],
    );

void main() {
  Future<(_FakeGroups, _CountingSyncEngine)> open(
    WidgetTester tester, {
    String myRole = 'OWNER',
    bool online = true,
  }) async {
    final groups = _FakeGroups();
    final engine = _CountingSyncEngine();
    final group = _group(myRole: myRole);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        groupsServiceProvider.overrideWithValue(groups),
        groupSyncEngineProvider.overrideWithValue(engine),
        groupDetailProvider('g1').overrideWith((ref) => Stream.value(group)),
        userProfileNotifierProvider.overrideWith(_Me.new),
        connectivityStateProvider
            .overrideWithValue(online ? ConnectivityState.online : ConnectivityState.deviceOffline),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(onPressed: () => showGroupMembersSheet(context, group), child: const Text('mở')),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    return (groups, engine);
  }

  testWidgets('xem đủ thành viên: trưởng nhóm lên đầu, đánh dấu (Bạn) và vai trò', (tester) async {
    await open(tester);

    expect(find.text('Thành viên (3)'), findsOneWidget);
    expect(find.text('An (Bạn)'), findsOneWidget);
    expect(find.text('Trưởng nhóm · Tham gia 01/01/2026'), findsOneWidget);
    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(y('An (Bạn)'), lessThan(y('Bình')));
    expect(y('Bình'), lessThan(y('Chi')));
    // Trưởng nhóm không tự xoá mình: chỉ 2 nút xoá cho 2 thành viên còn lại.
    expect(find.byTooltip('Xoá khỏi nhóm'), findsNWidgets(2));
  });

  testWidgets('trưởng nhóm xoá thành viên: xác nhận, gọi API, kéo lại nhóm', (tester) async {
    final (groups, engine) = await open(tester);

    await tester
        .tap(find.descendant(of: find.byKey(const ValueKey('member-m2')), matching: find.byTooltip('Xoá khỏi nhóm')));
    await tester.pumpAndSettle();
    expect(find.text('Xoá Bình khỏi nhóm?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Xoá'));
    await tester.pumpAndSettle();

    expect(groups.removed, ['m2']);
    expect(engine.refreshes, 1);
    expect(find.text('Đã xoá Bình khỏi nhóm'), findsOneWidget);
  });

  testWidgets('thành viên còn nợ: báo câu dễ hiểu thay cho số dư thô của server', (tester) async {
    final (groups, _) = await open(tester);
    groups.error = DioException(
      requestOptions: RequestOptions(path: '/groups/g1/members/m2'),
      error: const ApiException(statusCode: 400, errorCode: 'MEMBER_NON_ZERO_BALANCE', message: 'còn số dư -50000'),
    );

    await tester
        .tap(find.descendant(of: find.byKey(const ValueKey('member-m2')), matching: find.byTooltip('Xoá khỏi nhóm')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xoá'));
    await tester.pumpAndSettle();

    expect(find.text('Bình còn công nợ trong nhóm — thanh toán xong mới xoá được'), findsOneWidget);
  });

  testWidgets('thành viên thường chỉ xem, không có nút xoá', (tester) async {
    await open(tester, myRole: 'MEMBER');
    expect(find.text('Thành viên (3)'), findsOneWidget);
    expect(find.byTooltip('Xoá khỏi nhóm'), findsNothing);
  });

  testWidgets('mất mạng: nút xoá bị khoá, có lời báo', (tester) async {
    await open(tester, online: false);
    expect(find.text('Cần có mạng để xoá thành viên'), findsOneWidget);
    final button = tester.widget<IconButton>(find.byType(IconButton).first);
    expect(button.onPressed, isNull);
  });
}
