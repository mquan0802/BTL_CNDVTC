import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/router/app_router.dart';
import 'package:group_expense/features/balances/data/balances_service.dart';
import 'package:group_expense/features/balances/domain/payable.dart';
import 'package:group_expense/features/balances/presentation/payables_screen.dart';

import '../../support/offline_fakes.dart';

/// Người 1 thuộc nhóm g2 (máy chưa có chi tiết nhóm); còn lại thuộc g1 (đã có trong máy).
Payable payable(int i) => Payable(
      groupId: i == 1 ? 'g2' : 'g1',
      groupName: i == 1 ? 'Phòng trọ' : 'Đà Lạt',
      memberId: 'm$i',
      displayName: 'Người $i',
      avatarUrl: null,
      amount: '100000',
    );

class _FakeService extends BalancesService {
  _FakeService({this.total = 25, this.fail = false}) : super(dio: Dio());

  final int total;
  final bool fail;
  final pagesRequested = <int>[];

  @override
  Future<PayablePage> listMyPayables({int page = 1, int limit = 20}) async {
    pagesRequested.add(page);
    if (fail) throw DioException(requestOptions: RequestOptions(), type: DioExceptionType.connectionError);
    final start = (page - 1) * limit;
    final end = (start + limit).clamp(0, total);
    return PayablePage(
      items: [for (var i = start; i < end; i++) payable(i)],
      page: page,
      limit: limit,
      total: total,
      totalAmount: '${total * 100000}',
    );
  }
}

/// Trả về danh sách groupId đã mở màn Kế hoạch thanh toán.
Future<List<String>> _pump(WidgetTester tester, _FakeService service, {bool offline = false}) async {
  final opened = <String>[];
  final router = GoRouter(initialLocation: AppRoute.payables, routes: [
    GoRoute(
      path: AppRoute.payables,
      builder: (_, __) => PayablesScreen(openPlan: (_, group) async => opened.add(group.id)),
    ),
    GoRoute(
      path: '${AppRoute.groups}/:id',
      builder: (_, state) => Scaffold(body: Text('NHÓM ${state.pathParameters['id']}')),
    ),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      balancesServiceProvider.overrideWithValue(service),
      connectivityStateProvider.overrideWithValue(offline ? ConnectivityState.deviceOffline : ConnectivityState.online),
      groupDetailProvider('g1').overrideWith((ref) => Stream.value(groupDetail())),
      groupDetailProvider('g2').overrideWith((ref) => Stream.value(null)),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return opened;
}

void main() {
  testWidgets('hiện tổng, tên nhóm dưới tên người và chuyển trang', (tester) async {
    final service = _FakeService();
    await _pump(tester, service);

    expect(find.text('Tổng 2.500.000 đ · 25 khoản'), findsOneWidget);
    expect(find.text('Người 0'), findsOneWidget);
    expect(find.text('Phòng trọ'), findsOneWidget);
    expect(find.text('Trang 1 / 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Trang sau'));
    await tester.pumpAndSettle();

    expect(service.pagesRequested, [1, 2]);
    expect(find.text('Trang 2 / 2'), findsOneWidget);
    expect(find.text('Người 20'), findsOneWidget);
  });

  testWidgets('bấm dòng có nhóm trong máy → mở Kế hoạch thanh toán, quay về thì tải lại', (tester) async {
    final service = _FakeService();
    final opened = await _pump(tester, service);

    await tester.tap(find.text('Người 0'));
    await tester.pumpAndSettle();

    expect(opened, ['g1']);
    expect(service.pagesRequested, [1, 1]);
  });

  testWidgets('bấm dòng có nhóm chưa có trong máy → mở trang nhóm', (tester) async {
    await _pump(tester, _FakeService());

    await tester.tap(find.text('Người 1'));
    await tester.pumpAndSettle();

    expect(find.text('NHÓM g2'), findsOneWidget);
  });

  testWidgets('không nợ ai: câu trống', (tester) async {
    await _pump(tester, _FakeService(total: 0));

    expect(find.textContaining('Bạn không nợ ai'), findsOneWidget);
  });

  testWidgets('mất mạng: báo cần mạng, có nút Thử lại', (tester) async {
    await _pump(tester, _FakeService(fail: true), offline: true);

    expect(find.text('Cần có mạng để xem danh sách'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
  });

  testWidgets('lỗi tải khi có mạng: Thử lại gọi lại API', (tester) async {
    final service = _FakeService(fail: true);
    await _pump(tester, service);

    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    expect(service.pagesRequested, [1, 1]);
  });
}
