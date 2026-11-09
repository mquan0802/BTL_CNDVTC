import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/features/feedback/data/feedback_service.dart';
import 'package:group_expense/features/feedback/presentation/feedback_form_screen.dart';

class _RecordingService extends FeedbackService {
  _RecordingService() : super(dio: Dio());

  final calls = <Map<String, Object?>>[];

  @override
  Future<void> submit({required int rating, required List<String> tags, String? message}) async {
    calls.add({'rating': rating, 'tags': tags, 'message': message});
  }
}

void main() {
  late _RecordingService service;

  Future<void> pump(WidgetTester tester) async {
    service = _RecordingService();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        connectivityStateProvider.overrideWithValue(ConnectivityState.online),
        feedbackServiceProvider.overrideWithValue(service),
      ],
      // Mở màn qua một route khác: gửi xong màn tự pop, không được pop chính route gốc. Route gốc có
      // Scaffold như màn Hồ sơ thật, để SnackBar "Cảm ơn" có chỗ hiện sau khi màn đóng.
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FeedbackFormScreen())),
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  FilledButton sendButton(WidgetTester tester) => tester.widget<FilledButton>(find.byType(FilledButton));

  testWidgets('chưa chọn sao thì nút Gửi bị vô hiệu, chọn rồi thì bật', (tester) async {
    await pump(tester);
    expect(sendButton(tester).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('star-4')));
    await tester.pump();
    expect(sendButton(tester).onPressed, isNotNull);
  });

  testWidgets('gửi đúng số sao, nhãn theo thứ tự danh sách, lời nhắn', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('star-2')));
    await tester.tap(find.text('App chạy chậm'));
    await tester.tap(find.text('Lỗi app'));
    await tester.enterText(find.byType(TextField), 'Mở nhóm rất lâu');
    await tester.pump();

    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(service.calls, [
      {'rating': 2, 'tags': ['BUG', 'SLOW'], 'message': 'Mở nhóm rất lâu'},
    ]);
    expect(find.byType(FeedbackFormScreen), findsNothing); // gửi xong thì đóng màn
    expect(find.text('Cảm ơn bạn đã góp ý'), findsOneWidget);
  });
}
