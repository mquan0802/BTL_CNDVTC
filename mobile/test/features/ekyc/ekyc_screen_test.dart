import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/ekyc/data/identity_service.dart';
import 'package:group_expense/features/ekyc/presentation/ekyc_screen.dart';

void main() {
  testWidgets('chưa tích đồng ý xử lý dữ liệu sinh trắc thì không bắt đầu được', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: EkycScreen())));

    FilledButton start() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Bắt đầu'));
    expect(start().onPressed, isNull);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(start().onPressed, isNotNull);

    await tester.tap(find.text('Bắt đầu'));
    await tester.pump();
    expect(find.text('Bước 1/3 · Mặt trước CCCD'), findsOneWidget);
    expect(find.text('Tải ảnh lên'), findsOneWidget);
  });

  test('đọc kết quả từ máy chủ: bị từ chối có lý do và số lần còn lại', () {
    final result = VerificationResult.fromJson({
      'kycStatus': 'UNVERIFIED',
      'legalName': null,
      'verifiedAt': null,
      'attemptsLeft': 3,
      'result': 'REJECTED',
      'rejectReason': 'FACE_MISMATCH',
    });
    expect(result.passed, isFalse);
    expect(result.status.attemptsLeft, 3);
    expect(rejectReasonMessage(result.rejectReason!), contains('không khớp'));
  });

  test('đọc trạng thái đã xác minh', () {
    final status = IdentityStatus.fromJson({
      'kycStatus': 'VERIFIED',
      'legalName': 'NGUYỄN VĂN AN',
      'verifiedAt': '2026-12-13T03:00:00.000Z',
      'attemptsLeft': 4,
    });
    expect(status.isVerified, isTrue);
    expect(status.legalName, 'NGUYỄN VĂN AN');
    expect(status.verifiedAt!.toUtc(), DateTime.utc(2026, 12, 13, 3));
  });
}
