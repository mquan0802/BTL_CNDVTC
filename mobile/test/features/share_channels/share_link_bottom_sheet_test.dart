import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/share_channels/data/share_channels_service.dart';
import 'package:group_expense/features/share_channels/presentation/share_link_bottom_sheet.dart';

import '../../support/screen_sizes.dart';

ShareChannel _channel(String key, String launchType, String? template) => ShareChannel(
      id: key,
      key: key,
      label: key.toUpperCase(),
      iconUrl: null,
      launchType: launchType,
      urlTemplate: template,
      enabled: true,
      sortOrder: 0,
    );

class FakeShareChannelsService implements ShareChannelsService {
  @override
  Future<List<ShareChannel>> getEnabled() async => [
        _channel('telegram', 'url_template', 'https://t.me/share/url?url={link}'),
        _channel('zalo', 'copy_then_open', 'zalo://'),
        _channel('other', 'system_share', null),
      ];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const link = 'group_expense://friend/u1';

  late List<Uri> launched;
  late List<String> systemShared;
  late bool launchResult;

  Future<void> openSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shareChannelsServiceProvider.overrideWithValue(FakeShareChannelsService())],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showShareLinkBottomSheet(
                  context,
                  link: link,
                  launchUrlOverride: (uri) async {
                    launched.add(uri);
                    return launchResult;
                  },
                  systemShareOverride: (text) async => systemShared.add(text),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    launched = [];
    systemShared = [];
    launchResult = true;
  });

  testWidgets('hiện đúng các kênh đang bật lấy từ API', (tester) async {
    await openSheet(tester);

    expect(find.text('TELEGRAM'), findsOneWidget);
    expect(find.text('ZALO'), findsOneWidget);
    expect(find.text('OTHER'), findsOneWidget);
  });

  testWidgets('xoay ngang: bảng kênh không tràn, kênh cuối vẫn bấm tới được', (tester) async {
    useScreen(tester, landscapePhone);

    await openSheet(tester);
    await tester.ensureVisible(find.text('OTHER'));

    expect(find.text('OTHER').hitTestable(), findsOneWidget);
  });

  testWidgets('url_template mở URL đã thay {link}', (tester) async {
    await openSheet(tester);
    await tester.tap(find.text('TELEGRAM'));
    await tester.pumpAndSettle();

    expect(launched.single.toString(), 'https://t.me/share/url?url=group_expense%3A%2F%2Ffriend%2Fu1');
    expect(systemShared, isEmpty);
  });

  testWidgets('copy_then_open sao chép liên kết rồi mở app', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await openSheet(tester);
    await tester.tap(find.text('ZALO'));
    await tester.pumpAndSettle();

    expect(copied, link);
    expect(launched.single.toString(), 'zalo://');
  });

  testWidgets('system_share mở share sheet hệ điều hành', (tester) async {
    await openSheet(tester);
    await tester.tap(find.text('OTHER'));
    await tester.pumpAndSettle();

    expect(systemShared, [link]);
    expect(launched, isEmpty);
  });

  testWidgets('mở URL thất bại thì lùi về share sheet hệ điều hành', (tester) async {
    launchResult = false;
    await openSheet(tester);
    await tester.tap(find.text('TELEGRAM'));
    await tester.pumpAndSettle();

    expect(systemShared, [link]);
  });
}
