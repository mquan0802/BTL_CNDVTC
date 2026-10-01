import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/app_config.dart';
import 'core/logging/app_logger.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/maintenance_screen.dart';
import 'firebase_options.dart';

import 'features/profile/presentation/user_profile_notifier.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Mọi lỗi chưa được bắt trong cây widget đều đi qua đây, nhờ vậy không có lỗi
  // nào biến mất im lặng khi chạy trên máy thật.
  FlutterError.onError = (details) {
    AppLogger.error(
      details.exceptionAsString(),
      context: 'FlutterError',
      error: details.exception,
      stackTrace: details.stack,
    );
  };

  runApp(const ProviderScope(child: GroupExpenseApp()));
}

class GroupExpenseApp extends ConsumerWidget {
  const GroupExpenseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (AppConfig.maintenanceMode) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: const MaintenanceScreen(),
      );
    }

    final router = ref.watch(routerProvider);
    final profileAsync = ref.watch(userProfileNotifierProvider);
    final isDarkMode = profileAsync.value?.darkMode ?? false;

    return MaterialApp.router(
      title: 'Quản lý chi tiêu nhóm',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      routerConfig: router,
    );
  }
}
