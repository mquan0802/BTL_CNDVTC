import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/features/admin/data/bank_rules_admin_service.dart';
import 'package:group_expense/features/admin/presentation/bank_rule_form_screen.dart';
import 'package:group_expense/features/profile/domain/payout_account.dart';

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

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
  Future<List<Bank>> vietQrBanks() async => const [
        Bank(code: 'MB', name: 'MBBank'),
        Bank(code: 'TCB', name: 'Techcombank'),
      ];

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
  bankCode: 'MB',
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

  Future<void> pump(WidgetTester tester, {BankRule? rule, bool offline = false}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bankRulesAdminServiceProvider.overrideWithValue(service),
          if (offline) deviceOnlineProvider.overrideWith(_DeviceOffline.new),
        ],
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

  testWidgets('Lưu quy tắc mới gửi kèm code và ngân hàng, ô bỏ trống thành null', (tester) async {
    await pump(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Mã'), 'TCB_PUSH');
    await tester.tap(find.widgetWithText(DropdownButtonFormField<String>, 'Ngân hàng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Techcombank (TCB)').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Tên hiển thị'), 'Techcombank');
    await tester.enterText(find.widgetWithText(TextField, 'Package name'), 'com.techcombank.bb.app');
    await tester.enterText(find.widgetWithText(TextField, 'Mẫu tiền vào (regex)'), r'\+([\d.,]+)\s*VND');
    await tester.enterText(find.widgetWithText(TextField, 'Văn bản mẫu tiền vào'), 'TK: +2,000VND ND: BTL7K3M4X');

    await tapButton(tester, 'Lưu');

    expect(service.created.single, containsPair('code', 'TCB_PUSH'));
    expect(service.created.single, containsPair('bankCode', 'TCB'));
    expect(service.created.single, containsPair('debitAmountPattern', null));
    expect(find.byType(BankRuleFormScreen), findsNothing);
  });

  testWidgets('chưa chọn ngân hàng thì không gửi, báo phải chọn', (tester) async {
    await pump(tester);

    await tapButton(tester, 'Lưu');

    expect(service.created, isEmpty);
    expect(find.text('• Chọn ngân hàng cho quy tắc này'), findsOneWidget);
  });

  testWidgets('Sửa quy tắc hiện sẵn ngân hàng đã gắn', (tester) async {
    await pump(tester, rule: _rule);

    expect(find.text('MBBank (MB)'), findsOneWidget);
  });

  String fieldText(WidgetTester tester, String label) =>
      tester.widget<TextField>(find.widgetWithText(TextField, label)).controller!.text;

  group('tự tạo regex từ văn bản mẫu', () {
    testWidgets('nhập văn bản mẫu tiền vào khi ô regex trống thì tự điền regex', (tester) async {
      await pump(tester);

      await tester.enterText(
        find.widgetWithText(TextField, 'Văn bản mẫu tiền vào'),
        'TK 03xxx111|GD: +2,000VND 01/11/26 11:02 |SD: 12,516VND|ND: BTL0BGEB3',
      );
      await tester.pump();

      expect(fieldText(tester, 'Mẫu tiền vào (regex)'), r'\+([\d.,]+)\s*VND');
    });

    testWidgets('văn bản mẫu tiền ra tự điền regex tiền ra', (tester) async {
      await pump(tester);

      await tester.enterText(
        find.widgetWithText(TextField, 'Văn bản mẫu tiền ra'),
        'TK 03xxx111|GD: -2,000VND 01/11/26 11:05 |SD: 10,516VND|ND: BTL0BGEB3',
      );
      await tester.pump();

      expect(fieldText(tester, 'Mẫu tiền ra (regex, không bắt buộc)'), r'-([\d.,]+)\s*VND');
    });

    testWidgets('ô regex đã có thì không ghi đè; bấm Tạo regex từ văn bản mẫu mới thay', (tester) async {
      await pump(tester, rule: _rule);

      await tester.enterText(find.widgetWithText(TextField, 'Văn bản mẫu tiền vào'), 'GD +2.000đ ND BTL7K3M4X');
      await tester.pump();
      expect(fieldText(tester, 'Mẫu tiền vào (regex)'), r'\+([\d.,]+)\s*VND');

      await tester.ensureVisible(find.text('Tạo regex từ văn bản mẫu').first);
      await tester.tap(find.text('Tạo regex từ văn bản mẫu').first);
      await tester.pump();

      expect(fieldText(tester, 'Mẫu tiền vào (regex)'), r'\+([\d.,]+)\s*đ');
    });

    testWidgets('không đoán được thì báo nhập tay, ô regex để trống', (tester) async {
      await pump(tester);

      await tester.enterText(find.widgetWithText(TextField, 'Văn bản mẫu tiền vào'), 'So tien: 2,000 VND BTL7K3M4X');
      await tester.pump();

      expect(fieldText(tester, 'Mẫu tiền vào (regex)'), isEmpty);
      expect(find.textContaining('Không tự đoán được'), findsOneWidget);
    });
  });

  testWidgets('mất mạng: Thử ngay và Lưu bị chặn, có dòng giải thích', (tester) async {
    await pump(tester, rule: _rule, offline: true);

    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Thử ngay')).onPressed, isNull);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Lưu')).onPressed, isNull);
    expect(find.textContaining('Đang ngoại tuyến'), findsOneWidget);
  });

  testWidgets('Sửa thì khoá ô Mã', (tester) async {
    await pump(tester, rule: _rule);

    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Mã')).enabled, isFalse);
  });
}
