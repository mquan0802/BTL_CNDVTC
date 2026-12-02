import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/app_retry.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/core/offline/cache/group_finance.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/cache/sync_api.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/features/balances/data/balances_service.dart';
import 'package:group_expense/features/balances/domain/settlement_detail.dart';
import 'package:group_expense/features/balances/presentation/payment_qr_screen.dart';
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
  Future<void> createManual(String groupId, {required String toMemberId, required String amount}) async {
    calls.add('manual $toMemberId $amount');
  }

  @override
  Future<void> markPaid(String settlementId) async {
    calls.add('markPaid $settlementId');
  }

  /*
  @override
  Future<void> createRequest(String groupId, {required String toMemberId, required String amount}) async {
    calls.add('request $toMemberId $amount');
  }
  */
}

/// Máy chủ chặn vì người kia đang mở mã QR còn hạn (QT-18).
class _QrActiveBalancesService extends BalancesService {
  _QrActiveBalancesService() : super(dio: Dio());

  static const message = 'Đang có mã QR thanh toán còn hiệu lực giữa hai người. Thử lại sau 7 phút.';

  @override
  Future<void> createManual(String groupId, {required String toMemberId, required String amount}) =>
      Future.error(DioException(
        requestOptions: RequestOptions(path: '/'),
        error: const ApiException(statusCode: 409, errorCode: 'PAYMENT_QR_ACTIVE', message: message),
      ));
}

/// Máy chủ từ chối mở dòng QR vì người nhận chưa thiết lập tài khoản nhận tiền.
class _NoPayoutBalancesService extends BalancesService {
  _NoPayoutBalancesService() : super(dio: Dio());

  @override
  Future<SettlementDetail> createSelfPay(String groupId, {required String toMemberId, required String amount}) =>
      Future.error(DioException(
        requestOptions: RequestOptions(path: '/'),
        error: const ApiException(
            statusCode: 400, errorCode: 'PAYEE_PAYOUT_ACCOUNT_MISSING', message: 'Người nhận chưa thiết lập tài khoản nhận tiền'),
      ));
}

/// Gợi ý đi qua provider THẬT (kể cả `refetchOnReconnect`), chỉ phần gọi máy chủ là giả.
class _SuggestionsService extends BalancesService {
  _SuggestionsService(this.load) : super(dio: Dio());

  final Future<List<SettlementSuggestionItem>> Function() load;

  @override
  Future<List<SettlementSuggestionItem>> getSuggestions(String groupId) => load();
}

class _Offline extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.offline;
}

class _Online extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.online;
}

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

class _DeviceOnline extends DeviceOnlineNotifier {
  @override
  bool build() => true;
}

List<Override> _overrides({
  required GroupFinanceSummary summary,
  required BalancesService service,
  // Máy mất mạng thật (device + server đều coi là offline) — khác với máy có mạng
  // nhưng chỉ server chết (chỉ set networkStatusProvider), vì QT-22 phải báo đúng lý do.
  bool offline = false,
  bool serverDown = false,
  Future<List<SettlementSuggestionItem>> Function()? loadSuggestions,
  List<SettlementSuggestionItem> suggestions = const [],
  List<CachedSettlement> open = const [],
}) =>
    [
      balancesServiceProvider.overrideWithValue(loadSuggestions == null ? service : _SuggestionsService(loadSuggestions)),
      groupFinanceProvider('g1').overrideWith((ref) => Stream.value(summary)),
      openSettlementsProvider('g1').overrideWith((ref) => Stream.value(open)),
      if (loadSuggestions == null)
        suggestionsProvider('g1').overrideWith((ref) async => suggestions),
      groupSyncEngineProvider.overrideWithValue(_NoNetworkSyncEngine()),
      userProfileNotifierProvider.overrideWith(() => _FakeProfile()),
      networkStatusProvider.overrideWith((offline || serverDown) ? _Offline.new : _Online.new),
      deviceOnlineProvider.overrideWith(offline ? _DeviceOffline.new : _DeviceOnline.new),
    ];

void main() {
  group('mất mạng: gợi ý báo lỗi ngay, không quay vô tận', () {
    DioException offlineError() => DioException(
          requestOptions: RequestOptions(path: '/'),
          type: DioExceptionType.connectionError,
          error: ApiException.network('Không kết nối được máy chủ, kiểm tra lại đường truyền'),
        );

    testWidgets('lỗi hiện ngay kèm lý do đọc được, không còn vòng quay', (tester) async {
      await tester.pumpWidget(ProviderScope(
        retry: noAutoRetry,
        overrides: _overrides(
          summary: finance({'me': '30000', 'b': '-30000'}),
          service: _RecordingBalancesService(),
          offline: true,
          loadSuggestions: () => Future.error(offlineError()),
        ),
        child: MaterialApp(home: SettlementPlanScreen(group: detail())),
      ));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Không kết nối được máy chủ'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('có mạng lại thì tự tải lại gợi ý', (tester) async {
      var calls = 0;
      await tester.pumpWidget(ProviderScope(
        retry: noAutoRetry,
        overrides: _overrides(
          summary: finance({'me': '30000', 'b': '-30000'}),
          service: _RecordingBalancesService(),
          offline: true,
          loadSuggestions: () {
            calls++;
            return calls == 1 ? Future.error(offlineError()) : Future.value(const <SettlementSuggestionItem>[]);
          },
        ),
        child: MaterialApp(home: SettlementPlanScreen(group: detail())),
      ));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Không kết nối được máy chủ'), findsOneWidget);

      final container = ProviderScope.containerOf(tester.element(find.byType(SettlementPlanScreen)));
      container.read(deviceOnlineProvider.notifier).set(true);
      container.read(networkStatusProvider.notifier).set(NetworkStatus.online);
      await tester.pump();
      await tester.pump();

      expect(calls, 2);
      expect(find.textContaining('Không kết nối được máy chủ'), findsNothing);
    });
  });

  testWidgets('nút tạo yêu cầu thanh toán tạm thời bị ẩn khỏi màn hình', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(
        summary: finance({'me': '30000', 'b': '-50000'}),
        service: _RecordingBalancesService(),
      ),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Tạo yêu cầu thanh toán'), findsNothing);
  });

  group('QT-18: mỗi cặp chỉ một thanh toán đang mở', () {
    const suggestion = SettlementSuggestionItem(fromMemberId: 'me', toMemberId: 'b', amount: '30000');

    Future<T> pump<T extends BalancesService>(
      WidgetTester tester,
      CachedSettlement existing, {
      SettlementSuggestionItem item = suggestion,
      T? service,
    }) async {
      final svc = service ?? _RecordingBalancesService() as T;
      await tester.pumpWidget(ProviderScope(
        overrides: _overrides(
          summary: finance({item.fromMemberId: '-30000', item.toMemberId: '30000'}),
          service: svc,
          suggestions: [item],
          open: [existing],
        ),
        child: MaterialApp(home: SettlementPlanScreen(group: detail())),
      ));
      await tester.pumpAndSettle();
      return svc;
    }

    ButtonStyleButton button(WidgetTester tester, String label) =>
        tester.widget<ButtonStyleButton>(find.ancestor(of: find.text(label).first, matching: find.bySubtype<ButtonStyleButton>()));

    testWidgets('đã báo chuyển (AWAITING): thẻ gợi ý mờ, khóa nút, giải thích luật một thanh toán', (tester) async {
      await pump(tester, const CachedSettlement(
          id: 's1', payerMemberId: 'me', payeeMemberId: 'b', amount: '30000', status: 'AWAITING_CONFIRMATION'));

      expect(find.text('Yêu cầu từ thành viên'), findsNothing);
      expect(find.byType(Opacity), findsOneWidget);
      expect(button(tester, 'Thanh toán').onPressed, isNull);
      expect(button(tester, 'Tôi đã chuyển').onPressed, isNull);
      expect(find.textContaining('chỉ có 1 thanh toán đang chờ'), findsOneWidget);
    });

    testWidgets('đã mở QR rồi thoát (PENDING mình trả): không hiện mục yêu cầu, Tôi đã chuyển dùng lại dòng cũ', (tester) async {
      final service = await pump<_RecordingBalancesService>(tester,
          const CachedSettlement(id: 's1', payerMemberId: 'me', payeeMemberId: 'b', amount: '30000', status: 'PENDING'));

      expect(find.text('Yêu cầu từ thành viên'), findsNothing);
      expect(find.byType(Opacity), findsNothing);
      await tester.tap(find.text('Tôi đã chuyển'));
      await tester.pumpAndSettle();

      expect(service.calls, ['markPaid s1']);
    });

    // Nợ đảo chiều sau khi người kia mở QR rồi bỏ dở: dòng PENDING ngược chiều không thuộc gợi ý này.
    const staleReverse =
        CachedSettlement(id: 's1', payerMemberId: 'b', payeeMemberId: 'me', amount: '30000', status: 'PENDING');

    testWidgets('PENDING ngược chiều của người kia: không khóa thẻ, Tôi đã chuyển tạo thanh toán mới', (tester) async {
      final service = await pump<_RecordingBalancesService>(tester, staleReverse);

      expect(find.byType(Opacity), findsNothing);
      expect(find.text('Bạn cần chuyển khoản này'), findsOneWidget);
      await tester.tap(find.text('Tôi đã chuyển'));
      await tester.pumpAndSettle();

      expect(service.calls, ['manual b 30000']);
    });

    testWidgets('mình là bên nhận của gợi ý, PENDING cũ do mình mở chiều ngược: không hiện "Bạn đã mở mã QR"', (tester) async {
      await pump<_RecordingBalancesService>(
        tester,
        const CachedSettlement(id: 's1', payerMemberId: 'me', payeeMemberId: 'b', amount: '30000', status: 'PENDING'),
        item: const SettlementSuggestionItem(fromMemberId: 'b', toMemberId: 'me', amount: '30000'),
      );

      expect(find.textContaining('Bạn đã mở mã QR'), findsNothing);
      expect(find.textContaining('chuyển cho bạn'), findsOneWidget);
    });

    testWidgets('mã QR của người kia còn hạn: hiện đúng thông báo của máy chủ (có số phút)', (tester) async {
      await pump(tester, staleReverse, service: _QrActiveBalancesService());
      await tester.tap(find.text('Tôi đã chuyển'));
      await tester.pumpAndSettle();

      expect(find.text(_QrActiveBalancesService.message), findsOneWidget);
    });

    testWidgets('người nhận chưa có tài khoản ngân hàng: báo lý do, không mở màn QR', (tester) async {
      await pump(tester, staleReverse, service: _NoPayoutBalancesService());
      await tester.tap(find.text('Thanh toán'));
      await tester.pumpAndSettle();

      expect(find.text('Người nhận chưa thiết lập tài khoản nhận tiền trong Hồ sơ.'), findsOneWidget);
      expect(find.byType(PaymentQrScreen), findsNothing);
    });
  });

  testWidgets('chỉ hiện thẻ có mình: gợi ý và mục chờ xác nhận giữa người khác bị ẩn', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(
        summary: finance({'me': '-30000', 'b': '50000', 'c': '-20000'}),
        service: _RecordingBalancesService(),
        suggestions: const [
          SettlementSuggestionItem(fromMemberId: 'me', toMemberId: 'b', amount: '30000'),
          SettlementSuggestionItem(fromMemberId: 'c', toMemberId: 'b', amount: '20000'),
        ],
        open: const [
          CachedSettlement(id: 's9', payerMemberId: 'c', payeeMemberId: 'b', amount: '5000', status: 'AWAITING_CONFIRMATION'),
        ],
      ),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Bạn cần chuyển khoản này'), findsOneWidget);
    expect(find.text('Thành viên'), findsNothing); // 'c' không có trong detail() nên tên là "Thành viên"
    expect(find.text('Đang chờ xác nhận'), findsNothing);
  });

  testWidgets('mình đã cân bằng nhưng nhóm chưa: báo không có khoản nào của mình', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(
        summary: finance({'me': '0', 'b': '20000', 'c': '-20000'}),
        service: _RecordingBalancesService(),
        suggestions: const [SettlementSuggestionItem(fromMemberId: 'c', toMemberId: 'b', amount: '20000')],
      ),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Bạn cần chuyển khoản này'), findsNothing);
    expect(find.text('Bạn không có khoản nào cần chuyển hoặc nhận'), findsOneWidget);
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
    expect(find.text('Nên chuyển như sau'), findsNothing);
  });

  // ========================================================================================
  // Các test case dưới đây tạm thời được skip vì nút "Tạo yêu cầu thanh toán" tạm đóng
  // để tách riêng thành module đòi nợ cá nhân không phụ thuộc công nợ nhóm.
  // ========================================================================================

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
  }, skip: true);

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
  }, skip: true);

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
  }, skip: true);

  testWidgets('danh sách người trả hiện số nợ và đánh dấu người đã chọn', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(summary: finance({'me': '50000', 'b': '-50000'}), service: _RecordingBalancesService()),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tạo yêu cầu thanh toán'));
    await tester.pumpAndSettle();

    expect(find.text('Người trả'), findsOneWidget);
    expect(find.text('50.000 đ'), findsOneWidget);
    expect(find.byIcon(Icons.circle_outlined), findsOneWidget);

    await tester.tap(find.byKey(const Key('debtor-b')));
    await tester.pump();

    expect(find.byIcon(Icons.check_circle), findsOneWidget);
  }, skip: true);

  testWidgets('không ai đang nợ nhóm thì hiện lý do thay vì nút tắt im lặng', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(summary: finance({'me': '50000', 'b': '50000'}), service: _RecordingBalancesService()),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tạo yêu cầu thanh toán'));
    await tester.pumpAndSettle();

    expect(find.text('Không có thành viên nào đang nợ nhóm'), findsOneWidget);
  }, skip: true);

  testWidgets('ngoại tuyến: nút tạo yêu cầu thanh toán vô hiệu, kèm giải thích', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(summary: finance({'me': '30000', 'b': '-30000'}), service: _RecordingBalancesService(), offline: true),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Tạo yêu cầu thanh toán'));
    expect(button.onPressed, isNull);
    expect(find.text('Cần có mạng để thực hiện'), findsOneWidget);
  }, skip: true);

  testWidgets('máy chủ chết (máy vẫn có mạng): nút tạo yêu cầu vô hiệu, báo đúng lý do', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(
        summary: finance({'me': '30000', 'b': '-30000'}),
        service: _RecordingBalancesService(),
        serverDown: true,
      ),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Tạo yêu cầu thanh toán'));
    expect(button.onPressed, isNull);
    expect(find.text('Không kết nối được máy chủ. Vui lòng thử lại sau.'), findsOneWidget);
    expect(find.text('Cần có mạng để thực hiện'), findsNothing);
  }, skip: true);

  testWidgets('máy chủ chết giữa lúc sheet yêu cầu đang mở (máy vẫn có mạng) → vô hiệu, báo đúng lý do', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(summary: finance({'me': '30000', 'b': '-30000'}), service: _RecordingBalancesService()),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo yêu cầu thanh toán'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('debtor-b')));
    await tester.enterText(find.byKey(const Key('amount')), '10000');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(tester.element(find.byType(SettlementPlanScreen)));
    // Chỉ server chết — máy vẫn có mạng (deviceOnlineProvider không đổi).
    container.read(networkStatusProvider.notifier).set(NetworkStatus.offline);
    await tester.pumpAndSettle();

    final send = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Gửi yêu cầu'));
    expect(send.onPressed, isNull);
    expect(find.text('Không kết nối được máy chủ. Vui lòng thử lại sau.'), findsWidgets);
    expect(find.text('Cần có mạng để thực hiện'), findsNothing);
  }, skip: true);

  testWidgets('máy mất mạng thật giữa lúc sheet yêu cầu đang mở → vô hiệu, báo cần mạng', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(summary: finance({'me': '30000', 'b': '-30000'}), service: _RecordingBalancesService()),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo yêu cầu thanh toán'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('debtor-b')));
    await tester.enterText(find.byKey(const Key('amount')), '10000');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(tester.element(find.byType(SettlementPlanScreen)));
    container.read(deviceOnlineProvider.notifier).set(false);
    container.read(networkStatusProvider.notifier).set(NetworkStatus.offline);
    await tester.pumpAndSettle();

    final send = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Gửi yêu cầu'));
    expect(send.onPressed, isNull);
    expect(find.text('Cần có mạng để thực hiện'), findsWidgets);
  }, skip: true);
}
