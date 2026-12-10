import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/app_retry.dart';
import 'core/auth/auth_service.dart';
import 'core/config/app_config.dart';
import 'core/logging/app_logger.dart';
import 'core/offline/cache/offline_providers.dart';
import 'core/offline/storage/hive_local_store.dart';
import 'core/offline/storage/store_upgrade.dart';
import 'core/offline/sync/clock_offset.dart';
import 'core/offline/widgets/offline_shell.dart';
import 'core/privacy/amount_visibility.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/network/app_update.dart';
import 'core/network/dio_client.dart';
import 'core/widgets/force_update_screen.dart';
import 'core/widgets/maintenance_screen.dart';
import 'firebase_options.dart';

import 'features/app_settings/data/app_settings_service.dart';
import 'features/notifications/push/push_events_provider.dart';
import 'features/notifications/push/push_registrar.dart';
import 'features/profile/domain/theme_preference.dart';
import 'features/profile/presentation/theme_preference_ui.dart';
import 'features/profile/presentation/user_profile_notifier.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Mọi lỗi chưa được bắt trong cây widget đều đi qua đây, nhờ vậy không có lỗi
  // nào biến mất im lặng khi chạy trên máy thật. Đặt trước Firebase để bắt cả lỗi khởi động.
  FlutterError.onError = (details) {
    AppLogger.error(
      details.exceptionAsString(),
      context: 'FlutterError',
      error: details.exception,
      stackTrace: details.stack,
    );
  };
  // Lỗi bất đồng bộ không ai bắt (Future hỏng ngoài cây widget). Thiếu dòng này thì bản
  // phát hành chỉ in nó ra console — tức là mất, vì bản phát hành không đọc console.
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.error('$error', context: 'Uncaught', error: error, stackTrace: stack);
    return true;
  };

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  final localStore = await HiveLocalStore.open();
  await upgradeLocalStore(localStore);
  final clockOffset = await ClockOffset.load(localStore);
  final savedSettings = await readSavedAppSettings(localStore);
  final amountsHidden = await readAmountsHidden(localStore);
  runApp(
    ProviderScope(
      retry: noAutoRetry,
      overrides: [
        localStoreProvider.overrideWithValue(localStore),
        clockOffsetProvider.overrideWithValue(clockOffset),
        initialAmountsHiddenProvider.overrideWithValue(amountsHidden),
        if (savedSettings != null) initialAppSettingsProvider.overrideWithValue(savedSettings),
      ],
      child: const GroupExpenseApp(),
    ),
  );
}

class GroupExpenseApp extends ConsumerWidget {
  const GroupExpenseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seedColor = ref.watch(currentAppSettingsProvider).seedColor;
    // Bảo trì: cờ lúc build, hoặc máy chủ trả 503 MAINTENANCE (bật bằng env backend, kèm lời nhắn).
    final maintenanceMessage = ref.watch(maintenanceProvider);
    if (AppConfig.maintenanceMode || maintenanceMessage != null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(seedColor),
        home: maintenanceMessage == null ? const MaintenanceScreen() : MaintenanceScreen(message: maintenanceMessage),
      );
    }
    // Chưa biết máy chủ có bảo trì không (tối đa 3 giây) thì chưa cho vào app.
    if (ref.watch(maintenanceCheckProvider).isLoading) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(seedColor),
        home: const Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }
    final updateRequired = ref.watch(updateRequiredProvider);
    if (updateRequired != null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(seedColor),
        home: ForceUpdateScreen(updateUrl: updateRequired.updateUrl),
      );
    }

    final router = ref.watch(routerProvider);
    // Chỉ đọc hồ sơ khi đã có phiên: ở màn đăng nhập không được gọi /users/me.
    final authenticated = ref.watch(authStatusProvider).value == AuthStatus.authenticated;
    // Chưa đăng nhập thì giữ giao diện sáng như trước: màn đăng nhập chưa có tùy chọn của ai để đọc.
    final themePreference = authenticated
        ? (ref.watch(userProfileNotifierProvider).value?.themePreference ?? ThemePreference.system)
        : ThemePreference.light;

    // Đăng ký nhận push mỗi khi VỪA có phiên: mở app khi đã đăng nhập, hoặc vừa đăng nhập xong
    // (màn đăng nhập invalidate authStatusProvider). Đang có phiên mà provider tính lại thì bỏ qua.
    ref.listen<AsyncValue<AuthStatus>>(authStatusProvider, (previous, next) {
      if (next.value == AuthStatus.authenticated && previous?.value != AuthStatus.authenticated) {
        unawaited(ref.read(pushRegistrarProvider).register());
      }
    });
    // Chỉ nghe push khi đã đăng nhập: chưa đăng nhập thì không có gì để mở, và test khởi động app
    // (test/widget_test.dart) không phải đụng tới Firebase.
    if (authenticated) ref.watch(pushEventsProvider);

    return MaterialApp.router(
      title: 'Quản lý chi tiêu nhóm',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(seedColor),
      darkTheme: AppTheme.dark(seedColor),
      themeMode: themePreference.themeMode,
      routerConfig: router,
      scaffoldMessengerKey: ref.watch(scaffoldMessengerKeyProvider),
      // Chạm ra ngoài ô nhập thì đóng bàn phím. Mặc định Flutter chỉ làm vậy trên desktop/web, trên điện thoại
      // bàn phím che mất nút cuối màn (vd. "Hẹn giờ…", "Lưu nháp") mà không có cách nào hạ xuống.
      actions: {
        ...WidgetsApp.defaultActions,
        EditableTextTapOutsideIntent: CallbackAction<EditableTextTapOutsideIntent>(
          onInvoke: (intent) => intent.focusNode.unfocus(),
        ),
      },
      // Giao diện thiết kế cho điện thoại: trên tablet / màn ngang rộng, giữ nội dung trong khổ 600 (mốc "compact"
      // của Material) và căn giữa thay vì kéo dài danh sách, biểu mẫu hết màn. Một chỗ cho mọi màn.
      builder: (context, child) => ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: OfflineShell(child: child ?? const SizedBox.shrink()),
          ),
        ),
      ),
    );
  }
}
