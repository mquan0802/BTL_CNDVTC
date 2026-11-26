import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_router.dart';
import '../data/notifications_api.dart';
import '../presentation/notification_inbox_notifier.dart';
import '../presentation/unread_count_provider.dart';
import 'push_event_handler.dart';
import 'push_messaging_client.dart';
import 'push_registrar.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Key của ScaffoldMessenger gốc — để hiện banner push từ ngoài cây widget. Gắn vào `MaterialApp.router`.
final scaffoldMessengerKeyProvider = Provider<GlobalKey<ScaffoldMessengerState>>(
  (ref) => GlobalKey<ScaffoldMessengerState>(),
);

/// Nghe sự kiện push. `GroupExpenseApp` chỉ watch provider này khi ĐÃ đăng nhập; đăng xuất thì nó bị huỷ
/// (autoDispose) và mọi subscription được đóng.
final pushEventsProvider = Provider.autoDispose<void>((ref) {
  if (ref.watch(pushPlatformProvider) == null) return;
  final client = ref.watch(pushMessagingClientProvider);
  final router = ref.watch(routerProvider);
  final messenger = ref.watch(scaffoldMessengerKeyProvider);

  final handler = PushEventHandler(
    api: ref.watch(notificationsApiProvider),
    navigate: (route) => router.push(route),
    refresh: () {
      ref.invalidate(unreadCountProvider);
      ref.invalidate(notificationInboxProvider);
    },
    showBanner: (PushMessage message, String? route) {
      final text = [message.title, message.body].whereType<String>().join('\n');
      messenger.currentState?.showSnackBarNow(SnackBar(
        content: Text(text),
        action: route == null ? null : SnackBarAction(label: 'Xem', onPressed: () => router.push(route)),
        // Flutter ≥3.29 mặc định persist = (action != null) → banner có nút "Xem" không tự tắt.
        persist: false,
      ));
    },
  );

  final subscriptions = [
    client.onForegroundMessage.listen(handler.handleForeground),
    client.onMessageOpenedApp.listen(handler.handleOpened),
  ];
  // Mở app từ trạng thái TẮT HẲN bằng cú bấm vào thông báo: chờ khung hình đầu để router sẵn sàng.
  unawaited(client.getInitialMessage().then((message) {
    if (message == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(handler.handleOpened(message)));
  }));
  ref.onDispose(() {
    for (final subscription in subscriptions) {
      unawaited(subscription.cancel());
    }
  });
});
