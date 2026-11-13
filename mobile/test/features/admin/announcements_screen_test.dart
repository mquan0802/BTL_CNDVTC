import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/features/admin/data/announcements_api.dart';
import 'package:group_expense/features/admin/presentation/announcement_compose_screen.dart';
import 'package:group_expense/features/admin/presentation/announcements_screen.dart';

import '../../support/announcement_fakes.dart';

void main() {
  late FakeAnnouncementsApi api;

  setUp(() => api = FakeAnnouncementsApi());

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(ProviderScope(
      overrides: [announcementsApiProvider.overrideWithValue(api)],
      child: MaterialApp(home: home),
    ));
    await tester.pumpAndSettle();
  }

  /// Mở màn soạn từ một trang chủ giả, giữ lại kết quả pop để kiểm.
  Future<List<bool?>> pumpCompose(WidgetTester tester, [Announcement? a]) async {
    final popped = <bool?>[];
    await pump(
      tester,
      // Cần Scaffold ở trang chủ: SnackBar báo lỗi được hiện SAU khi màn soạn đã pop.
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => popped.add(await Navigator.of(context)
                .push<bool>(MaterialPageRoute(builder: (_) => AnnouncementComposeScreen(announcement: a)))),
            child: const Text('mở'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    return popped;
  }

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(find.widgetWithText(TextField, 'Tiêu đề'), 'Bảo trì');
    await tester.enterText(find.widgetWithText(TextField, 'Nội dung'), 'Tối nay 2h');
    await tester.pump();
  }

  group('AnnouncementsScreen', () {
    testWidgets('ba tab; tab Đã gửi hiện số đẩy', (tester) async {
      api.byStatus[AnnouncementStatus.draft] = [announcement('d1', title: 'Nháp A')];
      api.byStatus[AnnouncementStatus.sent] = [
        announcement('s1', title: 'Đã gửi B', status: AnnouncementStatus.sent, sentAt: DateTime(2026, 11, 1), pushed: 980, failed: 12),
      ];
      await pump(tester, const AnnouncementsScreen());

      expect(find.text('Nháp A'), findsOneWidget);
      await tester.tap(find.text('Đã gửi'));
      await tester.pumpAndSettle();
      expect(find.text('Đã gửi B'), findsOneWidget);
      expect(find.textContaining('Đẩy thành công 980 · Lỗi 12'), findsOneWidget);
    });

    testWidgets('tab trống hiện thông điệp', (tester) async {
      await pump(tester, const AnnouncementsScreen());
      expect(find.text('Chưa có thông báo nào'), findsOneWidget);
    });
  });

  group('AnnouncementComposeScreen', () {
    testWidgets('chưa nhập đủ thì ba nút bị khoá', (tester) async {
      await pumpCompose(tester);
      for (final label in ['Lưu nháp', 'Hẹn giờ…', 'Gửi ngay']) {
        final button = tester.widget<ButtonStyleButton>(find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
        expect(button.onPressed, isNull, reason: label);
      }
    });

    testWidgets('Lưu nháp → tạo rồi đóng màn với kết quả true', (tester) async {
      final popped = await pumpCompose(tester);
      await fill(tester);

      await tester.tap(find.text('Lưu nháp'));
      await tester.pumpAndSettle();

      expect(api.calls, ['create Bảo trì|Tối nay 2h']);
      expect(popped, [true]);
    });

    testWidgets('Gửi ngay → hỏi xác nhận, đồng ý thì tạo rồi gửi', (tester) async {
      await pumpCompose(tester);
      await fill(tester);

      await tester.tap(find.text('Gửi ngay'));
      await tester.pumpAndSettle();
      expect(find.text('Gửi tới tất cả người dùng?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Gửi'));
      await tester.pumpAndSettle();

      expect(api.calls, ['create Bảo trì|Tối nay 2h', 'send new']);
    });

    testWidgets('Gửi ngay → bấm Huỷ ở hộp xác nhận thì không gọi API', (tester) async {
      await pumpCompose(tester);
      await fill(tester);

      await tester.tap(find.text('Gửi ngay'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Huỷ'));
      await tester.pumpAndSettle();

      expect(api.calls, isEmpty);
    });

    testWidgets('Hẹn giờ… → chọn ngày giờ mặc định (1 giờ nữa) → lưu rồi hẹn', (tester) async {
      await pumpCompose(tester);
      await fill(tester);

      await tester.tap(find.text('Hẹn giờ…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK')); // date picker
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK')); // time picker
      await tester.pumpAndSettle();

      expect(api.calls, ['create Bảo trì|Tối nay 2h', 'schedule new']);
      expect(api.scheduledAt!.isAfter(DateTime.now()), isTrue);
    });

    testWidgets('mở thông báo đã hẹn → hiện giờ hẹn, Bỏ hẹn gọi unschedule', (tester) async {
      await pumpCompose(
        tester,
        announcement('a1', status: AnnouncementStatus.scheduled, sendAt: DateTime(2026, 12, 1, 8, 30)),
      );

      expect(find.textContaining('01/12/2026 08:30'), findsOneWidget);
      await tester.tap(find.text('Bỏ hẹn'));
      await tester.pumpAndSettle();

      expect(api.calls, ['unschedule a1']);
    });

    testWidgets('mở nháp → Xoá có xác nhận rồi gọi delete', (tester) async {
      await pumpCompose(tester, announcement('a1'));

      await tester.tap(find.byTooltip('Xoá nháp'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Xoá'));
      await tester.pumpAndSettle();

      expect(api.calls, ['delete a1']);
    });

    testWidgets('thông báo đã gửi → chỉ xem, không có nút thao tác', (tester) async {
      await pumpCompose(
        tester,
        announcement('a1', status: AnnouncementStatus.sent, sentAt: DateTime(2026, 11, 1), pushed: 5, failed: 0),
      );

      expect(find.text('Gửi ngay'), findsNothing);
      expect(find.textContaining('Đẩy thành công 5 · Lỗi 0'), findsOneWidget);
    });

    testWidgets('409 (vừa gửi theo lịch) → báo lỗi và đóng màn để danh sách tải lại', (tester) async {
      api.failWith = DioException(
        requestOptions: RequestOptions(path: '/'),
        error: const ApiException(
          statusCode: 409,
          errorCode: 'ANNOUNCEMENT_ALREADY_SENT',
          message: 'Thông báo này đã được gửi (có thể vừa gửi theo lịch)',
        ),
      );
      final popped = await pumpCompose(
        tester,
        announcement('a1', status: AnnouncementStatus.scheduled, sendAt: DateTime(2026, 12, 1, 8, 30)),
      );

      await tester.tap(find.text('Bỏ hẹn'));
      await tester.pumpAndSettle();

      expect(find.text('Thông báo này đã được gửi (có thể vừa gửi theo lịch)'), findsOneWidget);
      expect(popped, [true]);
    });

    testWidgets('lỗi khác → giữ màn để thử lại', (tester) async {
      api.failWith = Exception('mất mạng');
      final popped = await pumpCompose(tester);
      await fill(tester);

      await tester.tap(find.text('Lưu nháp'));
      await tester.pumpAndSettle();

      expect(popped, isEmpty);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });
}
