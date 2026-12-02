import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/bank_listener/data/bank_listener_bridge.dart';
import '../../../features/bank_listener/domain/bank_listener_setup.dart';
import '../../../features/notifications/presentation/unread_count_provider.dart';
import '../../../features/profile/presentation/user_profile_notifier.dart';
import '../../../features/sync/presentation/sync_status_banner.dart';
import '../../auth/auth_service.dart';
import '../../format/formatters.dart';
import '../../network/dio_client.dart';
import '../../router/app_router.dart';
import '../cache/network_status.dart';
import '../cache/offline_providers.dart';

/// Bọc toàn app (qua `builder` của MaterialApp.router): hiện thanh ngoại tuyến và
/// kích hoạt đồng bộ mọi nhóm khi app quay lại foreground hoặc mạng có lại.
class OfflineShell extends ConsumerStatefulWidget {
  const OfflineShell({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<OfflineShell> createState() => _OfflineShellState();
}

class _OfflineShellState extends ConsumerState<OfflineShell> with WidgetsBindingObserver {
  StreamSubscription<bool>? _connectivity;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _connectivity = ref.read(connectivityChangesProvider).listen((hasConnection) {
      ref.read(deviceOnlineProvider.notifier).set(hasConnection);
      if (hasConnection) {
        // Mạng máy vừa có lại: hỏi máy chủ ngay thay vì chờ nhịp 20 giây đầu của heartbeat. Thành công thì
        // `NetworkStatusInterceptor` chuyển online và listener trong build() tự đồng bộ; hỏng thì heartbeat thăm dò tiếp.
        if (ref.read(networkStatusProvider) == NetworkStatus.offline) {
          ref.read(dioProvider).get<dynamic>('/health').ignore();
        }
        _syncAll();
      } else {
        ref.read(networkStatusProvider.notifier).set(NetworkStatus.offline);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivity?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncAll();
      // Push tới lúc app ở nền không đi qua handler trong app — đếm lại huy hiệu chuông.
      ref.invalidate(unreadCountProvider);
    }
    // Spec G3-7 Mục 5.2: hẹn giờ thử lại chỉ chạy khi app ở foreground.
    if (state == AppLifecycleState.paused) ref.read(outboxSenderProvider).cancelRetry();
  }

  // Shell bọc cả màn đăng nhập: chưa có phiên thì không gọi API nào (tránh 401 khi khởi động).
  // Gửi hàng đợi TRƯỚC khi kéo: lượt kéo nhận luôn các khoản chi vừa gửi.
  Future<void> _syncAll() async {
    if (ref.read(networkStatusProvider) == NetworkStatus.offline) return;
    if (await ref.read(authServiceProvider).checkSession() != AuthStatus.authenticated) return;
    await ref.read(outboxSenderProvider).flush();
    ref.read(groupSyncEngineProvider).syncMyGroups();
    // Spec cổng lắng nghe Mục 3.5, 12.4: mở app là một mốc xả hàng đợi bên Kotlin, và là lúc tự khôi
    // phục danh tính thiết bị. Lỗi ở đây (mất mạng, server ngủ) không được làm hỏng lượt đồng bộ
    // chính — Kotlin tự giữ sự kiện để lần sau.
    if (ref.read(bankListenerBridgeProvider).isSupported) {
      final setup = ref.read(bankListenerSetupProvider);
      // Chờ hồ sơ tải xong để biết tài khoản nào đang đăng nhập; hỏng thì vẫn xả hàng, bỏ phần khôi phục.
      ref
          .read(userProfileNotifierProvider.future)
          .then<String?>((profile) => profile.id, onError: (Object _) => null)
          .then(setup.syncOnAppStart)
          .ignore();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(networkStatusProvider, (previous, next) {
      if (previous == NetworkStatus.offline && next == NetworkStatus.online) _syncAll();
    });
    ref.watch(connectionHeartbeatProvider);
    // Thanh báo chỉ hiện khi MÁY mất mạng; server chết thì vẫn xem dữ liệu cục bộ, không báo ngoại tuyến.
    final offline = !ref.watch(deviceOnlineProvider);
    final lastSyncedAt = ref.watch(groupSyncMetaProvider(groupsMetaKey)).value?.lastSyncedAt;
    final colorScheme = Theme.of(context).colorScheme;
    // Dải trạng thái đồng bộ (spec G3-8, Mục 7.1): chỉ hiện khi hàng đợi còn thay đổi.
    final snapshot = ref.watch(outboxSnapshotProvider).value;

    return Column(
      children: [
        if (offline)
          Material(
            color: colorScheme.inverseSurface,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 16, color: colorScheme.onInverseSurface),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        lastSyncedAt == null
                            ? 'Ngoại tuyến'
                            : 'Ngoại tuyến · dữ liệu cập nhật lúc ${formatDateTimeForDisplay(lastSyncedAt.toLocal())}',
                        style: TextStyle(fontSize: 12, color: colorScheme.onInverseSurface),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (snapshot != null && snapshot.total > 0)
          SyncStatusBanner(
            snapshot: snapshot,
            safeTop: !offline,
            onTap: () => ref.read(routerProvider).push(AppRoute.syncStatus),
          ),
        // Dải báo phía trên đã chiếm phần tai thỏ/thanh trạng thái: phần app bên dưới không được chừa thêm lần nữa,
        // nếu không mỗi màn (và mọi bảng dưới) mất một khoảng bằng thanh trạng thái. Luôn bọc (chỉ đổi cờ) để
        // không dựng lại cả cây điều hướng mỗi khi mất/có mạng.
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: offline || (snapshot != null && snapshot.total > 0),
            child: widget.child,
          ),
        ),
      ],
    );
  }
}
