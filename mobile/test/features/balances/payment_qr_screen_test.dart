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

  @override
  Future<PaymentIntent> createPaymentIntent(String settlementId) async {
    calls.add('createPaymentIntent $settlementId');
    final error = throwOnCreate;
    if (error != null) throw error;
    return const PaymentIntent(refCode: 'BTL7K3M4X', qrPayload: '00020101021138...6304ABCD', expiresAt: null);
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

      expect(service.calls, ['createPaymentIntent s1']);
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
  });
}
