import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/auth/auth_service.dart';
import 'package:group_expense/core/router/app_router.dart';

void main() {
  // Màn ngoài shell mà push '/groups/:id' (trong shell) → go_router dựng trang shell thứ hai trùng
  // pageKey → Navigator assert '!keyReservation.contains(key)'. Màn nào mở chi tiết nhóm phải ở trong shell.
  test('các màn mở chi tiết nhóm nằm trong ShellRoute', () {
    final container = ProviderContainer(overrides: [authServiceProvider.overrideWithValue(_Auth())]);
    addTearDown(container.dispose);
    final config = container.read(routerProvider).configuration;
    for (final path in [AppRoute.payables, AppRoute.notifications, '${AppRoute.groups}/x']) {
      expect(config.findMatch(Uri.parse(path)).matches.first, isA<ShellRouteMatch>(), reason: path);
    }
  });
}

class _Auth implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
