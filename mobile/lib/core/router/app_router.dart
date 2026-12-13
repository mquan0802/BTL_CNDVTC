import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/credit_sharing/presentation/credit_sharing_screen.dart';
import '../../features/admin/presentation/admin_gate.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/balances/presentation/payables_screen.dart';
import '../../features/bank_listener/presentation/bank_listener_screen.dart';
import '../../features/debt_book/presentation/debt_book_screen.dart';
import '../../features/friends/presentation/friends_screen.dart';
import '../../features/expenses/presentation/create_expense_screen.dart';
import '../../features/groups/presentation/group_detail_screen.dart';
import '../../features/groups/presentation/my_groups_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/notifications/presentation/notification_settings_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/share_channels/presentation/link_landing_screens.dart';
import '../../features/sync/presentation/sync_status_screen.dart';
import '../auth/auth_service.dart';
import '../widgets/main_shell.dart';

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
        // Giữ lại trang định mở (VD link mời từ ngoài app) để đăng nhập xong quay về đúng chỗ.
        // Chỉ lấy path + query: URI từ deep link còn mang scheme/host splitmate://app.
        final uri = state.uri;
        final from = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
        if (from == AppRoute.home) return AppRoute.login;
        return Uri(path: AppRoute.login, queryParameters: {'from': from}).toString();
      }
      if (authStatus == AuthStatus.authenticated && isOnLogin) {
        return AppRoute.home;
      }
      return null;
    },
    routes: <RouteBase>[
      // ── Bottom Navigation Shell ──
      ShellRoute(
        builder: (context, state, child) {
          // Xác định tab hiện tại dựa vào path — dùng startsWith vì các route
          // con lồng trong shell (VD chi tiết nhóm '/groups/:id') vẫn phải
          // sáng đúng tab 'Nhóm' chứ không chỉ khớp path gốc tuyệt đối.
          final location = state.matchedLocation;
          int currentIndex = 0;
          if (location.startsWith(AppRoute.groups)) {
            currentIndex = 1;
          } else if (location.startsWith(AppRoute.friends)) {
            currentIndex = 2;
          } else if (location.startsWith(AppRoute.debtBook)) {
            currentIndex = 3;
          } else if (location.startsWith(AppRoute.profile)) {
            currentIndex = 4;
          }

          return MainShell(
            currentIndex: currentIndex,
            onTabChanged: (index) {
              switch (index) {
                case 0:
                  GoRouter.of(context).go(AppRoute.home);
                case 1:
                  GoRouter.of(context).go(AppRoute.groups);
                case 2:
                  GoRouter.of(context).go(AppRoute.friends);
                case 3:
                  GoRouter.of(context).go(AppRoute.debtBook);
                case 4:
                  GoRouter.of(context).go(AppRoute.profile);
              }
            },
            child: child,
          );
        },
        routes: [
          GoRoute(
            path: AppRoute.home,
            name: 'home',
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: AppRoute.groups,
            name: 'groups',
            builder: (context, state) => const MyGroupsScreen(),
          ),
          GoRoute(
            path: AppRoute.friends,
            name: 'friends',
            builder: (context, state) => const FriendsScreen(),
          ),
          GoRoute(
            path: AppRoute.debtBook,
            name: 'debt-book',
            builder: (context, state) => const DebtBookScreen(),
          ),
          GoRoute(
            path: AppRoute.profile,
            name: 'profile',
            builder: (context, state) => const ProfileScreen(),
          ),

          // Chi tiết nhóm — lồng trong shell để footer không biến mất khi vào
          // trang này; nút quay lại vẫn tự động hiện vì đây là route được đẩy
          // vào Navigator lồng bên trong ShellRoute.
          GoRoute(
            path: '${AppRoute.groups}/:id',
            name: 'group-detail',
            builder: (context, state) => GroupDetailScreen(
              groupId: state.pathParameters['id']!,
              openExpenseId: state.uri.queryParameters['expenseId'],
              openTarget: state.uri.queryParameters['open'],
              openTargetId: state.uri.queryParameters['id'],
            ),
          ),

          // Hai màn dưới mở chi tiết nhóm ('/groups/:id', trong shell) nên phải nằm TRONG shell:
          // đặt ngoài shell rồi push route trong shell → go_router dựng trang shell thứ hai cùng
          // pageKey (ValueKey(route.hashCode)) → assert '!keyReservation.contains(key)' của Navigator.
          // ── Hộp thư thông báo ──
          GoRoute(
            path: AppRoute.notifications,
            name: 'notifications',
            builder: (context, state) => const NotificationsScreen(),
          ),

          // ── Bạn cần trả: người mình đang nợ trên mọi nhóm (spec 2026-11-14) ──
          GoRoute(
            path: AppRoute.payables,
            name: 'payables',
            builder: (context, state) => const PayablesScreen(),
          ),
        ],
      ),

      // ── Login (ngoài shell, không có bottom nav) ──
      GoRoute(
        path: AppRoute.login,
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),

      // ── Quản trị (ngoài shell, có nút quay lại) ──
      GoRoute(
        path: AppRoute.admin,
        name: 'admin',
        builder: (context, state) => const AdminGate(),
      ),

      // ── Chia sẻ hồ sơ uy tín cho tổ chức tín dụng (eKYC EK-03) ──
      GoRoute(
        path: AppRoute.creditSharing,
        name: 'credit-sharing',
        builder: (context, state) => const CreditSharingScreen(),
      ),

      // ── Tự động ghi nhận thanh toán (ngoài shell, có nút quay lại) ──
      GoRoute(
        path: AppRoute.bankListener,
        name: 'bank-listener',
        builder: (context, state) => const BankListenerScreen(),
      ),

      // ── Tạo/sửa khoản chi (ngoài shell, có nút quay lại) ──
      // groupId tùy chọn: có sẵn khi mở từ trong một nhóm cụ thể (nút "Thêm
      // khoản chi" / FAB / sửa 1 dòng), không có khi mở từ nút "Thêm chi
      // tiêu" ở Trang chủ (người dùng tự chọn nhóm trong form). expenseId có
      // sẵn khi mở để SỬA — luôn đi kèm groupId vì luôn mở từ 1 dòng trong
      // danh sách khoản chi của 1 nhóm cụ thể.
      GoRoute(
        path: AppRoute.createExpense,
        name: 'create-expense',
        builder: (context, state) => CreateExpenseScreen(
          groupId: state.uri.queryParameters['groupId'],
          expenseId: state.uri.queryParameters['expenseId'],
          pendingLocalId: state.uri.queryParameters['pendingLocalId'],
          deadLocalId: state.uri.queryParameters['deadLocalId'],
          conflictLocalId: state.uri.queryParameters['conflictLocalId'],
          compensateLocalId: state.uri.queryParameters['compensateLocalId'],
        ),
      ),

      // ── Trạng thái đồng bộ: thao tác chờ, đang gửi, xung đột (G3-8) ──
      GoRoute(
        path: AppRoute.syncStatus,
        name: 'sync-status',
        builder: (context, state) => const SyncStatusScreen(),
      ),

      // ── Cài đặt thông báo (ngoài shell, có nút quay lại) ──
      GoRoute(
        path: AppRoute.notificationSettings,
        name: 'notification-settings',
        builder: (context, state) => const NotificationSettingsScreen(),
      ),

      // ── Mở từ link chia sẻ splitmate://app/... (ngoài shell) ──
      GoRoute(
        path: '/invite/:token',
        name: 'invite-link',
        builder: (context, state) => InviteLinkScreen(token: state.pathParameters['token']!),
      ),
      GoRoute(
        path: '/friend/:userId',
        name: 'friend-link',
        builder: (context, state) => FriendLinkScreen(userId: state.pathParameters['userId']!),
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
  static const String groups = '/groups';
  static const String friends = '/friends';
  static const String profile = '/profile';
  static const String login = '/login';
  static const String admin = '/admin';
  static const String bankListener = '/bank-listener';
  static const String createExpense = '/expenses/new';
  static const String notifications = '/notifications';
  static const String syncStatus = '/sync-status';
  static const String notificationSettings = '/notification-settings';
  static const String payables = '/payables';
  static const String debtBook = '/debt-book';
  static const String creditSharing = '/credit-sharing';
}
