import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/cache/sync_api.dart';
import 'package:group_expense/features/groups/data/group_invites_service.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/groups/presentation/join_requests_banner.dart';

import '../../support/in_memory_local_store.dart';

class _FakeInvites extends GroupInvitesService {
  _FakeInvites(this.pending) : super(dio: Dio());

  final List<JoinRequest> pending;
  final approved = <String>[];
  final rejected = <String>[];

  @override
  Future<List<JoinRequest>> listJoinRequests(String groupId) async => List.of(pending);

  @override
  Future<void> approveJoinRequest(String groupId, String requestId) async {
    approved.add(requestId);
    pending.removeWhere((r) => r.id == requestId);
  }

  @override
  Future<void> rejectJoinRequest(String groupId, String requestId) async {
    rejected.add(requestId);
    pending.removeWhere((r) => r.id == requestId);
  }
}

class _CountingSyncEngine extends GroupSyncEngine {
  _CountingSyncEngine()
      : super(store: InMemoryLocalStore(), syncApi: SyncApi(dio: Dio()), groups: GroupsService(dio: Dio()));

  int refreshes = 0;

  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async => refreshes++;
}

JoinRequest _request(String id, String name) =>
    JoinRequest(id: id, displayName: name, avatarUrl: null, createdAt: DateTime(2026, 11, 14, 9));

void main() {
  Future<(_FakeInvites, _CountingSyncEngine)> pump(WidgetTester tester, List<JoinRequest> pending) async {
    final invites = _FakeInvites(pending);
    final engine = _CountingSyncEngine();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        groupInvitesServiceProvider.overrideWithValue(invites),
        groupSyncEngineProvider.overrideWithValue(engine),
      ],
      child: const MaterialApp(home: Scaffold(body: JoinRequestsBanner(groupId: 'g1'))),
    ));
    await tester.pumpAndSettle();
    return (invites, engine);
  }

  testWidgets('không có yêu cầu thì không hiện banner', (tester) async {
    await pump(tester, []);
    expect(find.byIcon(Icons.person_add_alt_1_rounded), findsNothing);
  });

  testWidgets('duyệt một người: gọi API, kéo lại nhóm, người đó rời danh sách', (tester) async {
    final (invites, engine) = await pump(tester, [_request('r1', 'An'), _request('r2', 'Bình')]);
    expect(find.text('2 người xin vào nhóm'), findsOneWidget);

    await tester.tap(find.text('2 người xin vào nhóm'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('join-request-r1')), matching: find.text('Duyệt')));
    await tester.pumpAndSettle();

    expect(invites.approved, ['r1']);
    expect(engine.refreshes, 1);
    expect(find.byKey(const ValueKey('join-request-r1')), findsNothing);
    expect(find.text('Bình xin vào nhóm'), findsOneWidget); // banner phía sau cập nhật theo
  });

  testWidgets('từ chối không kéo lại nhóm (thành viên không đổi)', (tester) async {
    final (invites, engine) = await pump(tester, [_request('r1', 'An')]);

    await tester.tap(find.text('An xin vào nhóm'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Từ chối'));
    await tester.pumpAndSettle();

    expect(invites.rejected, ['r1']);
    expect(engine.refreshes, 0);
    expect(find.text('Không còn yêu cầu nào đang chờ.'), findsOneWidget);
  });
}
