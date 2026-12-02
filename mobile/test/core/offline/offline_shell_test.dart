import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/auth/auth_service.dart';
import 'package:group_expense/core/network/dio_client.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/widgets/offline_shell.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

class _CountingEngine implements GroupSyncEngine {
  _CountingEngine(this.log);

  final List<String> log;
  int get syncAllCalls => log.where((e) => e == 'sync').length;

  @override
  Future<void> syncMyGroups({bool force = false}) async => log.add('sync');

  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LoggingSender extends CountingOutboxSender {
  _LoggingSender(this.log);

  final List<String> log;

  @override
  Future<void> flush() async {
    await super.flush();
    log.add('flush');
  }
}

class _Me extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u1', name: 'An', email: 'an@x');
}

void main() {
  late StreamController<bool> connectivity;
  late List<String> log;
  late _CountingEngine engine;
  late _LoggingSender sender;
  late ProviderContainer container;
  late _FakeServer server;

  Future<void> pump(WidgetTester tester) async {
    connectivity = StreamController<bool>();
    log = <String>[];
    engine = _CountingEngine(log);
    sender = _LoggingSender(log);
    server = _FakeServer();
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))
      ..httpClientAdapter = server
      ..interceptors.add(NetworkStatusInterceptor((s) => container.read(networkStatusProvider.notifier).set(s)));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(InMemoryLocalStore()),
          connectivityChangesProvider.overrideWithValue(connectivity.stream),
          groupSyncEngineProvider.overrideWithValue(engine),
          outboxSenderProvider.overrideWithValue(sender),
          authServiceProvider.overrideWithValue(_SignedInAuth()),
          dioProvider.overrideWithValue(dio),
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

  testWidgets('thanh Ngoại tuyến đã chiếm chỗ thanh trạng thái → màn bên dưới không chừa thêm lần nữa', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 72); // 24dp × 3 — thanh trạng thái
    addTearDown(tester.view.resetPadding);
    await pump(tester);
    double childTop() => MediaQuery.paddingOf(tester.element(find.text('nội dung'))).top;

    expect(childTop(), 24); // có mạng: màn tự chừa thanh trạng thái như thường

    connectivity.add(false);
    await tester.pumpAndSettle();
    expect(childTop(), 0);

    connectivity.add(true);
    await tester.pumpAndSettle();
    expect(childTop(), 24);
  });

  testWidgets('có kết nối lại → gửi hàng đợi TRƯỚC rồi mới kéo dữ liệu', (tester) async {
    await pump(tester);
    connectivity.add(true);
    await tester.pumpAndSettle();
    expect(log, ['flush', 'sync']);
  });

  testWidgets('app xuống nền → dừng hẹn giờ thử lại; quay lại → gửi tiếp', (tester) async {
    await pump(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(sender.cancels, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(log, ['flush', 'sync']);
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

  testWidgets('mạng máy có lại và máy chủ sống → đồng bộ ngay, không chờ nhịp thăm dò 20 giây', (tester) async {
    await pump(tester);
    connectivity.add(false);
    await tester.pumpAndSettle();
    server.up = true;

    connectivity.add(true);
    await tester.pumpAndSettle();

    expect(server.paths, ['/health']);
    expect(container.read(networkStatusProvider), NetworkStatus.online);
    expect(engine.syncAllCalls, 1);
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
    log = <String>[];
    engine = _CountingEngine(log);
    sender = _LoggingSender(log);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(InMemoryLocalStore()),
          connectivityChangesProvider.overrideWithValue(connectivity.stream),
          groupSyncEngineProvider.overrideWithValue(engine),
          outboxSenderProvider.overrideWithValue(sender),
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

  testWidgets('còn thay đổi chờ đồng bộ → hiện dải trạng thái; hàng đợi trống → không hiện (spec G3-8, Mục 7.1)', (
    tester,
  ) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    Future<void> pumpShell() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(store),
            outboxStoreProvider.overrideWithValue(outbox),
            connectivityChangesProvider.overrideWithValue(const Stream<bool>.empty()),
            groupSyncEngineProvider.overrideWithValue(_CountingEngine(<String>[])),
            outboxSenderProvider.overrideWithValue(CountingOutboxSender()),
            authServiceProvider.overrideWithValue(_SignedInAuth()),
            userProfileNotifierProvider.overrideWith(_Me.new),
          ],
          child: const MaterialApp(home: OfflineShell(child: Text('nội dung'))),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpShell();
    expect(find.textContaining('thay đổi'), findsNothing);

    await outbox.enqueueDelete(
      groupId: 'g1',
      ownerUserId: 'u1',
      base: {...expenseJson('e1', 'Ăn'), 'version': 1},
      clientTimestamp: DateTime.utc(2026),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 thay đổi chờ đồng bộ'), findsOneWidget);
  });

  testWidgets('tạo khoản chi lúc mất mạng, có mạng trở lại → tự gửi lên không cần bấm gì', (tester) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    final api = FakeOutboxApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          outboxStoreProvider.overrideWithValue(outbox),
          outboxApiProvider.overrideWithValue(api),
          connectivityChangesProvider.overrideWithValue(const Stream<bool>.empty()),
          groupSyncEngineProvider.overrideWithValue(_CountingEngine(<String>[])),
          authServiceProvider.overrideWithValue(_SignedInAuth()),
          userProfileNotifierProvider.overrideWith(_Me.new),
        ],
        child: const MaterialApp(home: OfflineShell(child: Text('nội dung'))),
      ),
    );
    final c = ProviderScope.containerOf(tester.element(find.text('nội dung')));
    // Không màn nào trong cây này tự đọc hồ sơ người dùng; đọc trước để `UserProfileNotifier`
    // kịp xong việc trước khi OutboxSender cần `.value` đồng bộ (readCurrentUserId không chờ `.future`).
    await c.read(userProfileNotifierProvider.future);
    // Máy chủ không với tới được (mất mạng thật, hoặc Wi-Fi có nhưng chưa ra được internet).
    c.read(networkStatusProvider.notifier).set(NetworkStatus.offline);
    await tester.pumpAndSettle();
    await outbox.enqueueCreate(
      groupId: 'g1',
      ownerUserId: 'u1',
      body: {'title': 'Ăn trưa', 'amount': '10000'},
      preview: {'title': 'Ăn trưa', 'amount': '10000', 'paidByMemberId': 'm1', 'spentAt': '2026-10-09T05:00:00.000Z', 'shares': <dynamic>[]},
    );
    await c.read(outboxSenderProvider).flush(); // đang ngoại tuyến: không gửi
    expect(api.keys, isEmpty);

    // Có mạng trở lại: trong app thật do heartbeat / request thành công chuyển trạng thái.
    c.read(networkStatusProvider.notifier).set(NetworkStatus.online);
    await tester.pumpAndSettle();

    expect(api.keys.length, 1);
    expect(await outbox.pending('u1'), isEmpty);
  });
}

/// Máy chủ mặc định không với tới được; `up = true` thì mọi request trả 200.
class _FakeServer implements HttpClientAdapter {
  bool up = false;
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    paths.add(options.path);
    if (!up) throw DioException.connectionError(requestOptions: options, reason: 'offline');
    return ResponseBody.fromString('{}', 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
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
