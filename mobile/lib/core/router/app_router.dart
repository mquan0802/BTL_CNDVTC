import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../auth/auth_service.dart';
import 'placeholder_page.dart';

/// Định tuyến toàn ứng dụng.
///
/// Mỗi người phụ trách một mảng tính năng sẽ thêm route của mình vào danh sách
/// `routes` bên dưới, và đặt màn hình trong thư mục `lib/features/<tên>/`.
/// Đường dẫn khai báo dưới dạng hằng số trong lớp `AppRoute` để không phải viết
/// chuỗi thô rải rác trong mã nguồn.
final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoute.home,
    debugLogDiagnostics: true,
    redirect: (context, state) async {
      final authStatus = await ref.read(authServiceProvider).checkSession();
      final isOnLogin = state.matchedLocation == AppRoute.login;

      if (authStatus == AuthStatus.unauthenticated && !isOnLogin) {
        return AppRoute.login;
      }
      if (authStatus == AuthStatus.authenticated && isOnLogin) {
        return AppRoute.home;
      }
      return null; // Không redirect
    },
    routes: <RouteBase>[
      GoRoute(
        path: AppRoute.home,
        name: 'home',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: AppRoute.login,
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoute.placeholder,
        name: 'placeholder',
        builder: (context, state) => const PlaceholderPage(),
      ),

      // >>> Các route của từng tính năng được thêm vào đây <<<
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Không tìm thấy trang')),
      body: Center(
        child: Text('Đường dẫn không tồn tại: ${state.uri}'),
      ),
    ),
  );
});

/// Danh sách đường dẫn của ứng dụng.
class AppRoute {
  const AppRoute._();

  static const String home = '/';
  static const String login = '/login';
  static const String placeholder = '/placeholder';
}
