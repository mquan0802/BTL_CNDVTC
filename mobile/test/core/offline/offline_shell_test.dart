import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/auth/auth_service.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/widgets/offline_shell.dart';

import '../../support/in_memory_local_store.dart';

class _CountingEngine implements GroupSyncEngine {
  int syncAllCalls = 0;

  @override
  Future<void> syncMyGroups({bool force = false}) async => syncAllCalls++;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late StreamController<bool> connectivity;
  late _CountingEngine engine;
  late ProviderContainer container;

  Future<void> pump(WidgetTester tester) async {
    connectivity = StreamController<bool>();
    engine = _CountingEngine();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(InMemoryLocalStore()),
          connectivityChangesProvider.overrideWithValue(connectivity.stream),
          groupSyncEngineProvider.overrideWithValue(engine),
          authServiceProvider.overrideWithValue(_SignedInAuth()),
        ],
        child: const MaterialApp(home: OfflineShell(child: Text('nội dung'))),
      ),
    );
    container = ProviderScope.containerOf(tester.element(find.text('nội dung')));
    await tester.pump();
  }

  testWidgets('mất kết nối → hiện thanh Ngoại tuyến', (tester) async {
    await pump(tester);
    expect(find.textContaining('Ngoại tuyến'), findsNothing);

    connectivity.add(false);
    await tester.pumpAndSettle();

    expect(find.textContaining('Ngoại tuyến'), findsOneWidget);
  });

  testWidgets('có kết nối lại → tự đồng bộ mọi nhóm', (tester) async {
    await pump(tester);
    connectivity.add(true);
    await tester.pump();
    expect(engine.syncAllCalls, 1);
  });

  testWidgets('trạng thái chuyển offline → online (do request thành công) → tự đồng bộ', (tester) async {
    await pump(tester);
    container.read(networkStatusProvider.notifier).set(NetworkStatus.offline);
    await tester.pumpAndSettle();
    container.read(networkStatusProvider.notifier).set(NetworkStatus.online);
    await tester.pumpAndSettle();
    expect(engine.syncAllCalls, 1);
    expect(find.textContaining('Ngoại tuyến'), findsNothing);
  });

  testWidgets('đang offline: quay lại foreground hoặc có mạng do hệ điều hành báo đều không gọi đồng bộ', (tester) async {
    await pump(tester);
    container.read(networkStatusProvider.notifier).set(NetworkStatus.offline);
    await tester.pumpAndSettle();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    connectivity.add(true);
    await tester.pumpAndSettle();

    expect(engine.syncAllCalls, 0);
  });

  testWidgets('server không phản hồi nhưng máy vẫn có mạng: KHÔNG hiện thanh Ngoại tuyến', (tester) async {
    await pump(tester);
    container.read(networkStatusProvider.notifier).set(NetworkStatus.offline);
    connectivity.add(true);
    await tester.pumpAndSettle();

    expect(find.textContaining('Ngoại tuyến'), findsNothing);
  });

  testWidgets('chưa đăng nhập (đang ở màn đăng nhập): khởi động và quay lại foreground không gọi đồng bộ', (tester) async {
    connectivity = StreamController<bool>();
    engine = _CountingEngine();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(InMemoryLocalStore()),
          connectivityChangesProvider.overrideWithValue(connectivity.stream),
          groupSyncEngineProvider.overrideWithValue(engine),
          authServiceProvider.overrideWithValue(_SignedOutAuth()),
        ],
        child: const MaterialApp(home: OfflineShell(child: Text('màn đăng nhập'))),
      ),
    );
    connectivity.add(true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(engine.syncAllCalls, 0);
  });
}

class _SignedOutAuth implements AuthService {
  @override
  Future<AuthStatus> checkSession() async => AuthStatus.unauthenticated;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SignedInAuth implements AuthService {
  @override
  Future<AuthStatus> checkSession() async => AuthStatus.authenticated;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
