import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/theme/app_theme.dart';
import 'package:group_expense/features/credit_sharing/data/credit_sharing_service.dart';
import 'package:group_expense/features/credit_sharing/presentation/credit_sharing_screen.dart';
import 'package:group_expense/features/ekyc/data/identity_service.dart';

Map<String, dynamic> consentJson({required String id, required String status, int accessCount = 0}) => {
      'id': id,
      'lenderName': 'Công ty Tài chính Demo',
      'lenderCode': 'DEMO_FINANCE',
      'scope': 'SCORE_AND_HISTORY_12M',
      'purpose': 'Thẩm định khoản vay tiêu dùng',
      'durationDays': 30,
      'status': status,
      'createdAt': '2026-12-13T03:00:00.000Z',
      'expiresAt': status == 'PENDING' ? null : '2027-01-12T03:00:00.000Z',
      'revokedAt': null,
      'consentHash': status == 'PENDING' ? null : 'a' * 64,
      'accessCount': accessCount,
      'lastAccessedAt': accessCount == 0 ? null : '2026-12-13T05:30:00.000Z',
    };

class FakeCreditSharingService implements CreditSharingService {
  FakeCreditSharingService(this.items);

  List<ShareConsent> items;
  final calls = <String>[];

  @override
  Future<List<ShareConsent>> list() async => items;

  @override
  Future<ShareConsent> decline(String id) async {
    calls.add('decline:$id');
    return items.firstWhere((c) => c.id == id);
  }

  @override
  Future<ShareConsent> revoke(String id) async {
    calls.add('revoke:$id');
    return items.firstWhere((c) => c.id == id);
  }

  @override
  Future<ShareConsent> approve(String id, {required String stepUpToken}) async {
    calls.add('approve:$id');
    return items.firstWhere((c) => c.id == id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeIdentityService implements IdentityService {
  @override
  Future<IdentityStatus> getStatus() async => const IdentityStatus(
        isVerified: true,
        legalName: 'NGUYỄN VĂN AN',
        bankAccountName: 'NGUYEN VAN AN',
        verifiedAt: null,
        attemptsLeft: 5,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<FakeCreditSharingService> pumpScreen(WidgetTester tester, List<Map<String, dynamic>> items) async {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final service = FakeCreditSharingService(items.map(ShareConsent.fromJson).toList());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        creditSharingServiceProvider.overrideWithValue(service),
        identityServiceProvider.overrideWithValue(FakeIdentityService()),
      ],
      // Theme thật của app: nút FilledButton rộng hết cỡ từng làm màn hình trắng khi nằm trong Row.
      child: MaterialApp(theme: AppTheme.light(Colors.green), home: const CreditSharingScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return service;
}

void main() {
  testWidgets('yêu cầu đang chờ hiện đủ ai xem, xem gì, để làm gì, đến khi nào; từ chối gọi máy chủ', (tester) async {
    final service = await pumpScreen(tester, [consentJson(id: 'c1', status: 'PENDING')]);

    expect(find.text('Đang chờ bạn quyết định'), findsOneWidget);
    for (final label in ['Ai xem: ', 'Xem gì: ', 'Để làm gì: ', 'Đến khi nào: ']) {
      expect(find.textContaining(label, findRichText: true), findsOneWidget);
    }
    expect(find.textContaining('lịch sử trả nợ 12 tháng', findRichText: true), findsOneWidget);
    expect(find.textContaining('30 ngày kể từ khi đồng ý', findRichText: true), findsOneWidget);

    await tester.tap(find.text('Từ chối'));
    await tester.pumpAndSettle();
    expect(service.calls, ['decline:c1']);
  });

  testWidgets('đồng ý: mở hộp quét mặt; huỷ quét thì không ký', (tester) async {
    final service = await pumpScreen(tester, [consentJson(id: 'c1', status: 'PENDING')]);

    await tester.tap(find.text('Đồng ý và quét mặt'));
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận bằng khuôn mặt'), findsOneWidget);
    expect(find.textContaining('Công ty Tài chính Demo xem hồ sơ uy tín'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Hủy'));
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);
  });

  testWidgets('đồng ý đang hiệu lực: hiện số lần đã xem; rút lại không cần quét mặt', (tester) async {
    final service = await pumpScreen(tester, [consentJson(id: 'c2', status: 'APPROVED', accessCount: 2)]);

    expect(find.text('Đang cho xem'), findsOneWidget);
    expect(find.textContaining('2 lần, gần nhất', findRichText: true), findsOneWidget);

    await tester.tap(find.text('Rút lại đồng ý'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Rút lại'));
    await tester.pumpAndSettle();
    expect(service.calls, ['revoke:c2']);
    expect(find.text('Xác nhận bằng khuôn mặt'), findsNothing);
  });

  testWidgets('không có yêu cầu nào thì báo trống', (tester) async {
    await pumpScreen(tester, []);
    expect(find.text('Chưa có yêu cầu xem hồ sơ nào.'), findsOneWidget);
  });
}
