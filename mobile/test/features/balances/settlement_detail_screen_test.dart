import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/cache/sync_api.dart';
import 'package:group_expense/features/balances/data/balances_service.dart';
import 'package:group_expense/features/balances/domain/settlement_detail.dart';
import 'package:group_expense/features/balances/presentation/settlement_detail_screen.dart';
import 'package:group_expense/features/balances/presentation/settlement_providers.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

const _groupId = 'g1';
const _settlementId = 's1';

GroupDetail _group() => GroupDetail(
      id: _groupId,
      name: 'Nhóm',
      avatarUrl: null,
      status: 'ACTIVE',
      myRole: 'OWNER',
      joinApproval: 'AUTO',
      members: [
        GroupMember(
            id: 'me', userId: 'u-me', displayName: 'Tôi', avatarUrl: null, role: 'OWNER', joinedAt: DateTime(2026)),
        GroupMember(
            id: 'b', userId: 'u-b', displayName: 'Bình', avatarUrl: null, role: 'MEMBER', joinedAt: DateTime(2026)),
      ],
    );

SettlementDetail _detail({
  String payerMemberId = 'me',
  String payeeMemberId = 'b',
  String status = 'PENDING',
  String paymentMethod = 'MANUAL',
  String? actualAmount,
}) =>
    SettlementDetail(
      id: _settlementId,
      groupId: _groupId,
      payerMemberId: payerMemberId,
      payeeMemberId: payeeMemberId,
      amount: '100000',
      paymentMethod: paymentMethod,
      status: status,
      createdByMemberId: payeeMemberId,
      confirmedAt: null,
      createdAt: DateTime(2026, 1, 1),
      actualAmount: actualAmount,
    );

/// Ghi lại các lượt kéo dữ liệu nhóm thay vì gọi mạng.
class _CountingSyncEngine extends GroupSyncEngine {
  _CountingSyncEngine()
      : super(store: InMemoryLocalStore(), syncApi: SyncApi(dio: Dio()), groups: GroupsService(dio: Dio()));

  final refreshed = <String>[];

  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async => refreshed.add(groupId);
}

class _FakeProfile extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u-me', name: 'Tôi', email: 'me@x');
}

class _RecordingBalancesService extends BalancesService {
  _RecordingBalancesService() : super(dio: Dio());

  final calls = <String>[];
  Object? throwOnCreatePaymentIntent;
  int warnings = 0;

  @override
  Future<int> getBankWarnings(String settlementId) async => warnings;

  @override
  Future<void> markPaid(String settlementId) async => calls.add('markPaid $settlementId');

  @override
  Future<void> confirm(String settlementId) async => calls.add('confirm $settlementId');

  @override
  Future<void> decline(String settlementId) async => calls.add('decline $settlementId');

  @override
  Future<void> cancel(String settlementId) async => calls.add('cancel $settlementId');

  @override
  Future<PaymentIntent> createPaymentIntent(String settlementId, {bool refresh = false}) async {
    calls.add('createPaymentIntent $settlementId');
    final error = throwOnCreatePaymentIntent;
    if (error != null) throw error;
    return const PaymentIntent(refCode: 'BTL7K3M4X', qrPayload: '00020101021138...', expiresAt: null);
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required SettlementDetail detail,
  required _RecordingBalancesService service,
  _CountingSyncEngine? engine,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userProfileNotifierProvider.overrideWith(() => _FakeProfile()),
        balancesServiceProvider.overrideWithValue(service),
        settlementDetailProvider(_settlementId).overrideWith((ref) async => detail),
        groupSyncEngineProvider.overrideWithValue(engine ?? _CountingSyncEngine()),
      ],
      child: MaterialApp(home: SettlementDetailScreen(group: _group(), settlementId: _settlementId)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('SettlementDetailScreen', () {
    testWidgets('PENDING, mình là người trả: hiện cả ba nút, bấm "Tôi đã chuyển" gọi markPaid', (tester) async {
      final service = _RecordingBalancesService();
      await _pump(tester, detail: _detail(), service: service);

      expect(find.text('Thanh toán trong hệ thống'), findsOneWidget);
      expect(find.text('Tôi đã chuyển'), findsOneWidget);
      expect(find.text('Từ chối'), findsOneWidget);

      await tester.tap(find.text('Tôi đã chuyển'));
      await tester.pumpAndSettle();

      expect(service.calls, contains('markPaid $_settlementId'));
    });

    testWidgets('AWAITING_CONFIRMATION, mình là người nhận: bấm "Xác nhận đã nhận" gọi confirm', (tester) async {
      final service = _RecordingBalancesService();
      final engine = _CountingSyncEngine();
      await _pump(tester,
          detail: _detail(status: 'AWAITING_CONFIRMATION', payeeMemberId: 'me', payerMemberId: 'b'),
          service: service,
          engine: engine);

      expect(find.text('Xác nhận đã nhận'), findsOneWidget);
      await tester.tap(find.text('Xác nhận đã nhận'));
      await tester.pumpAndSettle();

      expect(service.calls, contains('confirm $_settlementId'));
      // Kéo lại dữ liệu nhóm ngay: màn nhóm / kế hoạch / banner chờ xác nhận cập nhật mà không phải thoát ra vào lại.
      expect(engine.refreshed, [_groupId]);
    });

    testWidgets('COMPLETED: không còn nút hành động nào', (tester) async {
      final service = _RecordingBalancesService();
      await _pump(tester, detail: _detail(status: 'COMPLETED'), service: service);

      expect(find.text('Thanh toán trong hệ thống'), findsNothing);
      expect(find.text('Tôi đã chuyển'), findsNothing);
      expect(find.text('Xác nhận đã nhận'), findsNothing);
    });

    testWidgets('bấm "Thanh toán trong hệ thống" mở màn QR và gọi tạo payment intent', (tester) async {
      final service = _RecordingBalancesService();
      await _pump(tester, detail: _detail(), service: service);

      await tester.tap(find.text('Thanh toán trong hệ thống'));
      await tester.pumpAndSettle();

      expect(find.text('Thanh toán trong hệ thống'), findsAtLeastNWidgets(1)); // AppBar của màn QR
      expect(service.calls, contains('createPaymentIntent $_settlementId'));
    });

    testWidgets('màn QR báo lỗi rõ khi người nhận chưa thiết lập tài khoản', (tester) async {
      final service = _RecordingBalancesService()
        ..throwOnCreatePaymentIntent = httpError(400, code: 'PAYEE_PAYOUT_ACCOUNT_MISSING');
      await _pump(tester, detail: _detail(), service: service);

      await tester.tap(find.text('Thanh toán trong hệ thống'));
      await tester.pumpAndSettle();

      expect(find.textContaining('chưa thiết lập tài khoản nhận tiền'), findsOneWidget);
    });

    testWidgets('PENDING, mình là người nhận (đã tạo yêu cầu): chỉ có nút Hủy', (tester) async {
      final service = _RecordingBalancesService();
      await _pump(tester, detail: _detail(payeeMemberId: 'me', payerMemberId: 'b'), service: service);

      expect(find.text('Hủy yêu cầu'), findsOneWidget);
      expect(find.text('Thanh toán trong hệ thống'), findsNothing);
    });

    testWidgets('có tiền về sau khi thanh toán đã kết thúc thì hiện cảnh báo', (tester) async {
      final service = _RecordingBalancesService()..warnings = 1;

      await _pump(tester, detail: _detail(status: 'COMPLETED'), service: service);

      expect(find.textContaining('1 giao dịch ngân hàng'), findsOneWidget);
    });

    testWidgets('số thực nhận khác số yêu cầu thì hiện dòng Thực nhận', (tester) async {
      await _pump(
        tester,
        detail: _detail(status: 'COMPLETED', actualAmount: '98000'),
        service: _RecordingBalancesService(),
      );

      expect(find.text('Thực nhận'), findsOneWidget);
    });
  });
}
