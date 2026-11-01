import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/features/admin/data/bank_rules_admin_service.dart';
import 'package:group_expense/features/admin/presentation/bank_rule_form_screen.dart';

class _FakeRules implements BankRulesAdminService {
  Object? dryRunError;
  final created = <Map<String, dynamic>>[];

  @override
  Future<DryRunResult> dryRun(Map<String, dynamic> body) async {
    final error = dryRunError;
    if (error != null) throw error;
    return const DryRunResult(creditAmount: '2000', debitAmount: null, refCode: 'BTL7K3M4X');
  }

  @override
  Future<BankRule> create(Map<String, dynamic> body) async {
    created.add(body);
    return BankRule.fromJson({...body, 'id': 'r-new', 'enabled': true});
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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
  pendingFailures: 0,
);

void main() {
  late _FakeRules service;

  Future<void> pump(WidgetTester tester, {BankRule? rule}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [bankRulesAdminServiceProvider.overrideWithValue(service)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => BankRuleFormScreen(rule: rule))),
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  Future<void> tapButton(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  setUp(() => service = _FakeRules());

  testWidgets('Thử ngay hiện mã tham chiếu bắt được trước khi Lưu', (tester) async {
    await pump(tester);

    await tapButton(tester, 'Thử ngay');

    expect(find.textContaining('BTL7K3M4X'), findsOneWidget);
  });

  testWidgets('Thử ngay lỗi thì liệt kê từng lỗi kiểm của server', (tester) async {
    service.dryRunError = DioException(
      requestOptions: RequestOptions(path: '/'),
      error: const ApiException(
        statusCode: 400,
        errorCode: 'BANK_RULE_INVALID',
        message: 'Quy tắc ngân hàng không hợp lệ',
        details: {
          'errors': ['Mẫu tiền vào: không khớp văn bản mẫu'],
        },
      ),
    );
    await pump(tester);

    await tapButton(tester, 'Thử ngay');

    expect(find.text('• Mẫu tiền vào: không khớp văn bản mẫu'), findsOneWidget);
  });

  testWidgets('Lưu quy tắc mới gửi kèm code, ô bỏ trống thành null', (tester) async {
    await pump(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Mã'), 'TCB_PUSH');
    await tester.enterText(find.widgetWithText(TextField, 'Tên hiển thị'), 'Techcombank');
    await tester.enterText(find.widgetWithText(TextField, 'Package name'), 'com.techcombank.bb.app');
    await tester.enterText(find.widgetWithText(TextField, 'Mẫu tiền vào (regex)'), r'\+([\d.,]+)\s*VND');
    await tester.enterText(find.widgetWithText(TextField, 'Văn bản mẫu tiền vào'), 'TK: +2,000VND ND: BTL7K3M4X');

    await tapButton(tester, 'Lưu');

    expect(service.created.single, containsPair('code', 'TCB_PUSH'));
    expect(service.created.single, containsPair('debitAmountPattern', null));
    expect(find.byType(BankRuleFormScreen), findsNothing);
  });

  testWidgets('Sửa thì khoá ô Mã', (tester) async {
    await pump(tester, rule: _rule);

    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Mã')).enabled, isFalse);
  });
}
