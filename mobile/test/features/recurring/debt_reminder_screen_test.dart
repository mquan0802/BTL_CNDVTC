import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/features/recurring/data/recurring_service.dart';
import 'package:group_expense/features/recurring/domain/debt_reminder_models.dart';
import 'package:group_expense/features/recurring/presentation/debt_reminder_screen.dart';

DebtorItem debtor(String id, String name, {bool reminded = false}) =>
    DebtorItem(memberId: id, displayName: name, avatarUrl: null, amount: '100000', remindedToday: reminded);

/// 25 người: trang 1 có 20 người (m0…m19), trang 2 có 5 người (m20…m24). m1 đã được nhắc hôm nay.
class _FakeService extends RecurringService {
  _FakeService({this.total = 25, this.result = const RemindResult(sent: [], alreadyReminded: [], notOwing: [])})
      : super(dio: Dio());

  final int total;
  final RemindResult result;
  final pagesRequested = <int>[];
  final reminds = <({List<String>? ids, bool all})>[];

  @override
  Future<DebtorPage> listDebtors(String groupId, {int page = 1, int limit = 20}) async {
    pagesRequested.add(page);
    final start = (page - 1) * limit;
    final end = (start + limit).clamp(0, total);
    return DebtorPage(
      items: [for (var i = start; i < end; i++) debtor('m$i', 'Người $i', reminded: i == 1)],
      page: page,
      limit: limit,
      total: total,
    );
  }

  @override
  Future<RemindResult> remindDebtors(String groupId, {List<String>? memberIds, bool all = false}) async {
    reminds.add((ids: memberIds, all: all));
    return result;
  }
}

class _Online extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.online;
}

class _Offline extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.offline;
}

class _DeviceOnline extends DeviceOnlineNotifier {
  @override
  bool build() => true;
}

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

Future<void> _pump(WidgetTester tester, _FakeService service, {bool offline = false}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      recurringServiceProvider.overrideWithValue(service),
      networkStatusProvider.overrideWith(offline ? _Offline.new : _Online.new),
      deviceOnlineProvider.overrideWith(offline ? _DeviceOffline.new : _DeviceOnline.new),
    ],
    child: const MaterialApp(home: DebtReminderScreen(groupId: 'g1', groupName: 'Đà Lạt')),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hiện tổng số người, trang 1 / 2 và chuyển trang', (tester) async {
    final service = _FakeService();
    await _pump(tester, service);

    expect(find.text('25 người đang nợ bạn'), findsOneWidget);
    expect(find.text('Trang 1 / 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Trang sau'));
    await tester.pumpAndSettle();

    expect(service.pagesRequested, [1, 2]);
    expect(find.text('Trang 2 / 2'), findsOneWidget);
    expect(find.text('Người 20'), findsOneWidget);
  });

  testWidgets('người đã nhắc hôm nay bị khoá ô chọn và có nhãn', (tester) async {
    await _pump(tester, _FakeService());

    expect(find.text('Đã nhắc hôm nay'), findsOneWidget);
    final tile = tester.widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, 'Người 1'));
    expect(tile.onChanged, isNull);
  });

  testWidgets('danh sách đã chọn giữ qua các trang và gửi đúng ID', (tester) async {
    final service = _FakeService(result: const RemindResult(sent: ['m0', 'm20'], alreadyReminded: [], notOwing: []));
    await _pump(tester, service);

    await tester.tap(find.text('Người 0'));
    await tester.tap(find.byTooltip('Trang sau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Người 20'));
    await tester.pump();
    expect(find.text('Nhắc 2 người đã chọn'), findsOneWidget);

    await tester.tap(find.text('Nhắc 2 người đã chọn'));
    await tester.pumpAndSettle();

    expect(service.reminds.single.ids, ['m0', 'm20']);
    expect(service.reminds.single.all, isFalse);
    expect(find.text('Đã gửi 2 người'), findsOneWidget);
    expect(find.text('Nhắc 0 người đã chọn'), findsOneWidget);
  });

  testWidgets('Nhắc tất cả hỏi xác nhận rồi gửi all', (tester) async {
    final service = _FakeService(result: const RemindResult(sent: ['m0'], alreadyReminded: ['m1'], notOwing: []));
    await _pump(tester, service);

    await tester.tap(find.text('Nhắc tất cả'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nhắc tất cả 25 người đang nợ bạn?'), findsOneWidget);
    await tester.tap(find.text('Gửi nhắc nợ'));
    await tester.pumpAndSettle();

    expect(service.reminds.single.all, isTrue);
    expect(find.text('Đã gửi 1 người · 1 người đã được nhắc trước đó'), findsOneWidget);
  });

  testWidgets('không ai nợ: hiện câu trống và ẩn nút gửi', (tester) async {
    await _pump(tester, _FakeService(total: 0));

    expect(find.text('Không ai đang nợ bạn trong nhóm này'), findsOneWidget);
    expect(find.text('Nhắc tất cả'), findsNothing);
  });

  testWidgets('mất mạng: nút gửi bị khoá và có lý do', (tester) async {
    await _pump(tester, _FakeService(), offline: true);

    expect(find.text('Cần có mạng để nhắc nợ'), findsOneWidget);
    final all = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Nhắc tất cả'));
    expect(all.onPressed, isNull);
  });
}
