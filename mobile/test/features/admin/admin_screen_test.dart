import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/admin/presentation/admin_screen.dart';
import 'package:group_expense/features/share_channels/data/share_channels_service.dart';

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

void main() {
  late FakeAdminShareChannelsService fake;

  Future<void> pumpAdmin(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [shareChannelsServiceProvider.overrideWithValue(fake)],
        child: const MaterialApp(home: AdminScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() => fake = FakeAdminShareChannelsService());

  testWidgets('liệt kê mọi kênh kể cả đang tắt, kèm hai khối đang phát triển', (tester) async {
    await pumpAdmin(tester);

    expect(find.text('SMS / Tin nhắn'), findsOneWidget);
    expect(find.text('Zalo'), findsOneWidget);
    expect(find.text('Cấu hình hệ thống'), findsOneWidget);
    expect(find.text('Đẩy thông báo'), findsOneWidget);
    expect(find.text('Đang trong quá trình phát triển'), findsNWidgets(2));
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

    await tester.tap(find.byIcon(Icons.add));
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
}
