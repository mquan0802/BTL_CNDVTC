import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/features/notifications/data/notifications_api.dart';
import 'package:group_expense/features/notifications/domain/notification_models.dart';
import 'package:group_expense/features/notifications/presentation/notification_settings_screen.dart';

import '../../support/notification_fakes.dart';

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

void main() {
  late FakeNotificationsApi api;

  Future<void> pumpSettings(WidgetTester tester, {bool offline = false}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        notificationsApiProvider.overrideWithValue(api),
        if (offline) deviceOnlineProvider.overrideWith(_DeviceOffline.new),
      ],
      child: const MaterialApp(home: NotificationSettingsScreen()),
    ));
    await tester.pumpAndSettle();
  }

  SwitchListTile switchFor(WidgetTester tester, String type) =>
      tester.widget<SwitchListTile>(find.byKey(ValueKey('setting-PUSH-$type')));

  setUp(() {
    api = FakeNotificationsApi()
      ..settings = const NotificationSettings(
        channels: [NotificationChannelInfo(key: 'PUSH', label: 'Thông báo đẩy')],
        items: [
          NotificationSettingItem(channelKey: 'PUSH', type: 'DEBT_REMINDER', enabled: true, mandatory: true),
          NotificationSettingItem(channelKey: 'PUSH', type: 'EXPENSE_UPDATED', enabled: true, mandatory: false),
        ],
      );
  });

  testWidgets('hiện nhãn tiếng Việt theo từng kênh, kèm câu giải thích hộp thư vẫn giữ tin', (tester) async {
    await pumpSettings(tester);

    expect(find.text('Thông báo đẩy'), findsOneWidget);
    expect(find.text('Nhắc nợ'), findsOneWidget);
    expect(find.text('Khoản chi được sửa'), findsOneWidget);
    expect(find.textContaining('vẫn nằm trong hộp thư'), findsOneWidget);
  });

  testWidgets('nhắc nợ: công tắc bật, bị khoá, có chú thích bắt buộc', (tester) async {
    await pumpSettings(tester);

    final tile = switchFor(tester, 'DEBT_REMINDER');
    expect(tile.value, isTrue);
    expect(tile.onChanged, isNull);
    expect(find.text('Bắt buộc — không thể tắt'), findsOneWidget);
  });

  testWidgets('tắt một loại → công tắc tắt ngay và gửi đúng dòng lên API', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.byKey(const ValueKey('setting-PUSH-EXPENSE_UPDATED')));
    await tester.pumpAndSettle();

    expect(switchFor(tester, 'EXPENSE_UPDATED').value, isFalse);
    expect(api.updatedSettings.single.type, 'EXPENSE_UPDATED');
    expect(api.updatedSettings.single.enabled, isFalse);
  });

  testWidgets('API lỗi → công tắc trả về như cũ và báo lỗi', (tester) async {
    api.failWith = Exception('mất mạng');
    await pumpSettings(tester);

    await tester.tap(find.byKey(const ValueKey('setting-PUSH-EXPENSE_UPDATED')));
    await tester.pumpAndSettle();

    expect(switchFor(tester, 'EXPENSE_UPDATED').value, isTrue);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('mất mạng → mọi công tắc bị khoá', (tester) async {
    await pumpSettings(tester, offline: true);

    expect(switchFor(tester, 'EXPENSE_UPDATED').onChanged, isNull);
  });

  testWidgets('không có kênh nào đang bật → báo rõ ràng', (tester) async {
    api.settings = const NotificationSettings(channels: [], items: []);
    await pumpSettings(tester);

    expect(find.text('Hiện chưa có kênh thông báo nào được bật'), findsOneWidget);
  });
}
