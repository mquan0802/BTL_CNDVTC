import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/features/admin/data/bank_rules_admin_service.dart';
import 'package:group_expense/features/admin/presentation/admin_screen.dart';
import 'package:group_expense/features/notifications/data/notifications_api.dart';
import 'package:group_expense/features/notifications/domain/notification_models.dart';
import 'package:group_expense/features/share_channels/data/share_channels_service.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/notification_fakes.dart';

class FakeAdminShareChannelsService implements ShareChannelsService {
  final updates = <String, Map<String, dynamic>>{};
  final creates = <Map<String, dynamic>>[];

  var _channels = [
    const ShareChannel(
      id: 'c1', key: 'sms', label: 'SMS / Tin nhắn', iconUrl: null,
      launchType: 'url_template', urlTemplate: 'sms:?body={link}', enabled: true, sortOrder: 1,
    ),
    const ShareChannel(
      id: 'c2', key: 'zalo', label: 'Zalo', iconUrl: null,
      launchType: 'copy_then_open', urlTemplate: 'zalo://', enabled: false, sortOrder: 2,
    ),
  ];

  @override
  Future<List<ShareChannel>> adminListAll() async => _channels;

  @override
  Future<ShareChannel> adminUpdate(String id, Map<String, dynamic> body) async {
    updates[id] = body;
    _channels = [
      for (final c in _channels)
        c.id == id
            ? ShareChannel(
                id: c.id, key: c.key, label: c.label, iconUrl: c.iconUrl, launchType: c.launchType,
                urlTemplate: c.urlTemplate, enabled: body['enabled'] as bool? ?? c.enabled, sortOrder: c.sortOrder,
              )
            : c,
    ];
    return _channels.firstWhere((c) => c.id == id);
  }

  @override
  Future<ShareChannel> adminCreate(Map<String, dynamic> body) async {
    creates.add(body);
    final created = ShareChannel.fromJson({'id': 'new', 'enabled': true, 'sortOrder': 0, ...body});
    _channels = [..._channels, created];
    return created;
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

class FakeBankRulesAdminService implements BankRulesAdminService {
  final updates = <String, Map<String, dynamic>>{};
  Object? listError;

  @override
  Future<List<BankRule>> listAll() async {
    final error = listError;
    if (error != null) throw error;
    return _rules;
  }

  static const _rules = [
        BankRule(
          id: 'r1',
          code: 'MB_PUSH',
          label: 'MB Bank (app)',
          channel: 'PUSH',
          packageName: 'com.mbmobile',
          creditAmountPattern: r'\+([\d.,]+)\s*VND',
          debitAmountPattern: null,
          sampleText: 'GD: +2,000VND ND: BTL7K3M4X',
          debitSampleText: null,
          enabled: true,
          pendingFailures: 3,
        ),
      ];

  @override
  Future<BankRule> update(String id, Map<String, dynamic> body) async {
    updates[id] = body;
    return (await listAll()).first;
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeAdminShareChannelsService fake;
  late FakeBankRulesAdminService rulesFake;
  late FakeNotificationsApi notificationsFake;

  late InMemoryLocalStore store;

  Future<void> pumpAdmin(WidgetTester tester, {bool offline = false}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        // Key mới = container mới: mô phỏng mở lại màn (kho cục bộ thì giữ nguyên).
        key: UniqueKey(),
        overrides: [
          shareChannelsServiceProvider.overrideWithValue(fake),
          bankRulesAdminServiceProvider.overrideWithValue(rulesFake),
          notificationsApiProvider.overrideWithValue(notificationsFake),
          localStoreProvider.overrideWithValue(store),
          if (offline) deviceOnlineProvider.overrideWith(_DeviceOffline.new),
        ],
        child: const MaterialApp(home: AdminScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    fake = FakeAdminShareChannelsService();
    rulesFake = FakeBankRulesAdminService();
    notificationsFake = FakeNotificationsApi();
    store = InMemoryLocalStore();
  });

  testWidgets('liệt kê mọi kênh kể cả đang tắt, kèm khối đẩy thông báo đã hoạt động', (tester) async {
    await pumpAdmin(tester);

    expect(find.text('SMS / Tin nhắn'), findsOneWidget);
    expect(find.text('Zalo'), findsOneWidget);
    expect(find.text('Cấu hình ngân hàng'), findsOneWidget);
    expect(find.text('Đẩy thông báo'), findsOneWidget);
    // Khối "đang phát triển" cuối cùng đã thay bằng form gửi thật (cổng thông báo, G3-3).
    expect(find.text('Đang trong quá trình phát triển'), findsNothing);
  });

  testWidgets('gạt switch gửi PATCH enabled và cập nhật danh sách', (tester) async {
    await pumpAdmin(tester);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    expect(fake.updates['c1'], {'enabled': false});
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
  });

  testWidgets('thêm kênh mới qua form rồi thấy ngay trong danh sách', (tester) async {
    await pumpAdmin(tester);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Mã kênh (key)'), 'telegram');
    await tester.enterText(find.widgetWithText(TextFormField, 'Tên hiển thị'), 'Telegram');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Mẫu URL'),
      'https://t.me/share/url?url={link}',
    );
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();

    expect(fake.creates.single, containsPair('key', 'telegram'));
    expect(fake.creates.single, containsPair('launchType', 'url_template'));
    expect(find.text('Telegram'), findsOneWidget);
  });

  testWidgets('hiện quy tắc ngân hàng kèm huy hiệu số sự kiện chưa đọc được', (tester) async {
    await pumpAdmin(tester);

    expect(find.text('MB Bank (app)'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('gạt công tắc quy tắc ngân hàng gửi enabled=false', (tester) async {
    await pumpAdmin(tester);

    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();

    expect(rulesFake.updates['r1'], {'enabled': false});
  });

  testWidgets('mất mạng: vẫn xem cấu hình ngân hàng đã lưu, thêm và bật/tắt bị chặn', (tester) async {
    await pumpAdmin(tester); // có mạng: tải và lưu bản sao
    rulesFake.listError = DioException(
      requestOptions: RequestOptions(path: '/'),
      error: ApiException.network('Không kết nối được máy chủ, kiểm tra lại đường truyền'),
    );

    await pumpAdmin(tester, offline: true); // mở lại màn khi mất mạng

    expect(find.text('MB Bank (app)'), findsOneWidget);
    expect(find.textContaining('Đang ngoại tuyến'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch).last).onChanged, isNull);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Thêm')).onPressed, isNull);
  });

  testWidgets('đẩy thông báo: soạn và gửi → gọi API đúng nội dung, báo số người nhận thật', (tester) async {
    notificationsFake.broadcastResult = const BroadcastResult(inbox: 120, push: 80);
    await pumpAdmin(tester);

    await tester.ensureVisible(find.text('Soạn'));
    await tester.tap(find.text('Soạn'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Tiêu đề'), 'Bảo trì');
    await tester.enterText(find.widgetWithText(TextField, 'Nội dung'), 'Tối nay 2h sáng');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Gửi'));
    await tester.pumpAndSettle();

    expect(notificationsFake.broadcasts, [('Bảo trì', 'Tối nay 2h sáng')]);
    expect(find.text('Đã gửi tới 120 người dùng (80 người nhận thông báo đẩy)'), findsOneWidget);
  });

  testWidgets('đẩy thông báo: chưa nhập đủ tiêu đề và nội dung thì nút Gửi bị khoá', (tester) async {
    await pumpAdmin(tester);

    await tester.ensureVisible(find.text('Soạn'));
    await tester.tap(find.text('Soạn'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Tiêu đề'), 'Bảo trì');
    await tester.pump();

    final send = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Gửi'));
    expect(send.onPressed, isNull);
  });

  testWidgets('đẩy thông báo: API lỗi → dialog vẫn mở để gửi lại, có báo lỗi', (tester) async {
    notificationsFake.failWith = Exception('mất mạng');
    await pumpAdmin(tester);

    await tester.ensureVisible(find.text('Soạn'));
    await tester.tap(find.text('Soạn'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Tiêu đề'), 'Bảo trì');
    await tester.enterText(find.widgetWithText(TextField, 'Nội dung'), 'Tối nay');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Gửi'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, 'Gửi'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('đẩy thông báo: mất mạng thì nút Soạn bị khoá', (tester) async {
    await pumpAdmin(tester, offline: true);

    final compose = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Soạn'));
    expect(compose.onPressed, isNull);
  });
}
