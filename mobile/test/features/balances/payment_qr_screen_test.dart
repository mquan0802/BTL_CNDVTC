import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/balances/data/balances_service.dart';
import 'package:group_expense/features/balances/domain/settlement_detail.dart';
import 'package:group_expense/features/balances/presentation/payment_qr_screen.dart';

import '../../support/offline_fakes.dart';

class _RecordingBalancesService extends BalancesService {
  _RecordingBalancesService() : super(dio: Dio());

  final calls = <String>[];
  Object? throwOnCreate;
  Object? throwOnMarkPaid;
  DateTime? expiresAt;
  String refCodeOnRefresh = 'BTL999999';
  String statusOnPoll = 'PENDING';
  int polls = 0;

  @override
  Future<SettlementDetail> getSettlement(String settlementId) async {
    polls++;
    return SettlementDetail(
      id: settlementId,
      groupId: 'g1',
      payerMemberId: 'me',
      payeeMemberId: 'b',
      amount: '100000',
      paymentMethod: 'GATEWAY',
      status: statusOnPoll,
      createdByMemberId: 'me',
      confirmedAt: statusOnPoll == 'COMPLETED' ? DateTime(2026, 10, 28, 14, 32) : null,
      createdAt: DateTime(2026, 10, 28),
    );
  }

  @override
  Future<PaymentIntent> createPaymentIntent(String settlementId, {bool refresh = false}) async {
    calls.add('createPaymentIntent $settlementId refresh=$refresh');
    final error = throwOnCreate;
    if (error != null) throw error;
    return PaymentIntent(
      refCode: refresh ? refCodeOnRefresh : 'BTL7K3M4X',
      qrPayload: '00020101021138...6304ABCD',
      // Mã mới sinh ra luôn còn hiệu lực — chỉ mã CŨ (trước refresh) mới dùng `expiresAt` của test.
      expiresAt: refresh ? DateTime.now().add(const Duration(minutes: 15)) : expiresAt,
    );
  }

  @override
  Future<void> markPaid(String settlementId) async {
    calls.add('markPaid $settlementId');
    final error = throwOnMarkPaid;
    if (error != null) throw error;
  }
}

Future<_RecordingBalancesService> _pump(WidgetTester tester, {_RecordingBalancesService? service}) async {
  final svc = service ?? _RecordingBalancesService();
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [balancesServiceProvider.overrideWithValue(svc)],
      child: const MaterialApp(
        home: PaymentQrScreen(settlementId: 's1', amount: '100000', payeeName: 'Bình'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return svc;
}

void main() {
  group('PaymentQrScreen', () {
    testWidgets('mở màn tự tạo mã QR, hiện mã tham chiếu và số tiền', (tester) async {
      final service = await _pump(tester);

      expect(service.calls, ['createPaymentIntent s1 refresh=false']);
      expect(find.textContaining('BTL7K3M4X'), findsOneWidget);
      expect(find.textContaining('Bình'), findsAtLeastNWidgets(1)); // tên người nhận hiện ở cả tiêu đề và chú thích
      expect(find.byType(FilledButton), findsOneWidget);
    });

    testWidgets('bấm "Tôi đã chuyển khoản" gọi markPaid và trả về true cho màn trước', (tester) async {
      final service = _RecordingBalancesService();
      bool? popped;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [balancesServiceProvider.overrideWithValue(service)],
          child: MaterialApp(
            home: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  popped = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => const PaymentQrScreen(settlementId: 's1', amount: '100000', payeeName: 'Bình'),
                    ),
                  );
                },
                child: const Text('mo'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('mo'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tôi đã chuyển khoản'));
      await tester.pumpAndSettle();

      expect(service.calls, contains('markPaid s1'));
      expect(popped, true);
    });

    testWidgets('lỗi sinh QR hiện thông báo rõ, không rơi vào nhánh thành công', (tester) async {
      final failing = _RecordingBalancesService()..throwOnCreate = httpError(403, code: 'NOT_PAYER');
      await _pump(tester, service: failing);

      expect(find.textContaining('Chỉ người trả'), findsOneWidget);
      expect(find.text('Tôi đã chuyển khoản'), findsNothing); // nút này chỉ render ở nhánh thành công
    });

    // Không dùng pumpAndSettle ở hai test này: màn có Timer.periodic (đếm ngược)
    // chạy mỗi giây, pumpAndSettle có thể không bao giờ thấy "ổn định". Dùng
    // pump() tường minh để kiểm soát đúng số khung hình cần.
    testWidgets('có expiresAt thì hiện đếm ngược dạng mm:ss', (tester) async {
      final service = _RecordingBalancesService()..expiresAt = DateTime.now().add(const Duration(minutes: 5));
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [balancesServiceProvider.overrideWithValue(service)],
          child: const MaterialApp(home: PaymentQrScreen(settlementId: 's1', amount: '100000', payeeName: 'Bình')),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Hết hạn sau 04:5'), findsOneWidget); // 04:59 hoặc 04:58 tùy thời điểm chạy
    });

    testWidgets('mã đã hết hạn thì che QR và bấm Tạo mã mới sinh mã khác', (tester) async {
      final service = _RecordingBalancesService()
        ..expiresAt = DateTime.now().subtract(const Duration(seconds: 1))
        ..refCodeOnRefresh = 'BTL999999';
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [balancesServiceProvider.overrideWithValue(service)],
          child: const MaterialApp(home: PaymentQrScreen(settlementId: 's1', amount: '100000', payeeName: 'Bình')),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Mã đã hết hạn'), findsAtLeastNWidgets(1));
      expect(find.textContaining('BTL7K3M4X'), findsNothing); // mã cũ không còn hiện

      // Trước khi mở dialog, chỉ có một "Tạo mã mới" (nút trong lớp phủ QR).
      await tester.tap(find.text('Tạo mã mới'));
      await tester.pump();

      // Dialog xác nhận mở — giờ có hai "Tạo mã mới" (nút phủ QR + nút trong dialog).
      // Lấy đúng nút trong AlertDialog.
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Tạo mã mới')));
      await tester.pump();
      await tester.pump();

      expect(service.calls, contains('createPaymentIntent s1 refresh=true'));
      expect(find.textContaining('BTL999999'), findsOneWidget);
    });

    testWidgets('listener ghi nhận tiền ra: màn đổi sang "đang xử lý", nút tự báo bị khoá', (tester) async {
      final service = await _pump(tester);
      service.statusOnPoll = 'AWAITING_CONFIRMATION';

      await tester.pump(const Duration(seconds: 3));
      await tester.pump();

      expect(find.text('Đã ghi nhận chuyển khoản · đang xử lý'), findsOneWidget);
      expect(find.text('Tôi đã chuyển khoản'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Đã báo chuyển khoản')).onPressed, isNull);
    });

    testWidgets('hoàn tất thì hiện giờ hoàn tất, ẩn nút và ngừng hỏi', (tester) async {
      final service = await _pump(tester);
      service.statusOnPoll = 'COMPLETED';

      await tester.pump(const Duration(seconds: 3));
      await tester.pump();

      expect(find.text('Hoàn tất'), findsOneWidget);
      expect(find.text('Tôi đã chuyển khoản'), findsNothing);
      final pollsAtFinish = service.polls;
      await tester.pump(const Duration(seconds: 9));
      expect(service.polls, pollsAtFinish);
    });
  });
}
