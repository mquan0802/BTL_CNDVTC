import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/features/admin/data/bank_rules_admin_service.dart';
import 'package:group_expense/features/admin/presentation/bank_rule_failures_screen.dart';
import 'package:group_expense/features/admin/presentation/bank_rule_form_screen.dart';

// Đúng cấu trúc thông báo MB Bank thật; tên và số tài khoản đã thay bằng dữ liệu giả.
const _debitText = 'TK 03xxx111|GD: -2,000VND 03/11/26 01:08 |SD: 12,516VND|DEN: NGUYEN VAN A - -0123456789|'
    'ND: BTLH8YWEA - Ma giao dich/ Trace 187351';

const _rule = BankRule(
  id: 'r1',
  code: 'MB_PUSH',
  label: 'MB Bank',
  channel: 'PUSH',
  packageName: 'com.mbmobile',
  creditAmountPattern: r'\+([\d.,]+)\s*VND',
  debitAmountPattern: null,
  sampleText: 'GD: +2,000VND ND: BTL7K3M4X',
  debitSampleText: null,
  enabled: true,
  pendingFailures: 1,
);

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

class _FakeRules implements BankRulesAdminService {
  @override
  Future<List<BankEventFailureItem>> failures(String id) async => [
        BankEventFailureItem(id: 'e1', receivedAt: DateTime(2026, 11, 3, 1, 8), refCode: 'BTLH8YWEA', rawText: _debitText),
      ];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<void> pump(WidgetTester tester, {bool offline = false}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bankRulesAdminServiceProvider.overrideWithValue(_FakeRules()),
          if (offline) deviceOnlineProvider.overrideWith(_DeviceOffline.new),
        ],
        child: const MaterialApp(home: BankRuleFailuresScreen(rule: _rule)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('thông báo tiền ra khi quy tắc chưa có mẫu tiền ra: nói rõ nguyên nhân', (tester) async {
    await pump(tester);

    expect(find.textContaining('chưa có mẫu tiền ra'), findsOneWidget);
    expect(find.text('Dùng làm mẫu tiền ra'), findsOneWidget);
  });

  testWidgets('Dùng làm mẫu tiền ra: mở form với văn bản và regex tiền ra điền sẵn', (tester) async {
    await pump(tester);

    await tester.tap(find.text('Dùng làm mẫu tiền ra'));
    await tester.pumpAndSettle();

    expect(find.byType(BankRuleFormScreen), findsOneWidget);
    String field(String label) => tester.widget<TextField>(find.widgetWithText(TextField, label)).controller!.text;
    expect(field('Văn bản mẫu tiền ra'), _debitText);
    expect(field('Mẫu tiền ra (regex, không bắt buộc)'), r'-([\d.,]+)\s*VND');
    // Mẫu tiền vào đang dùng được thì giữ nguyên.
    expect(field('Mẫu tiền vào (regex)'), r'\+([\d.,]+)\s*VND');
  });

  testWidgets('mất mạng: Xử lý lại bị chặn', (tester) async {
    await pump(tester, offline: true);

    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Xử lý lại')).onPressed, isNull);
  });
}
