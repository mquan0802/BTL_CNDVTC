import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../data/notifications_api.dart';
import 'firebase_push_messaging_client.dart';
import 'push_messaging_client.dart';

/// Vòng đời token FCM: đăng ký khi có phiên, đăng ký lại khi token xoay vòng, huỷ khi đăng xuất.
///
/// KHÔNG BAO GIỜ ném lỗi — không nhận được push là chuyện nhỏ hơn hẳn việc đăng nhập hay đăng xuất
/// bị hỏng (cùng nguyên tắc với QĐ-14 phía backend).
class PushRegistrar {
  PushRegistrar({required PushMessagingClient client, required NotificationsApi api, required String? platform})
      : _client = client,
        _api = api,
        _platform = platform;

  final PushMessagingClient _client;
  final NotificationsApi _api;

  /// `'android'` | `'ios'`; `null` = nền tảng chưa hỗ trợ push → không làm gì.
  final String? _platform;

  String? _token;
  StreamSubscription<String>? _refreshSubscription;

  /// Gọi mỗi khi VỪA có phiên (mở app khi đã đăng nhập, hoặc vừa đăng nhập xong).
  Future<void> register() async {
    final platform = _platform;
    if (platform == null) return;
    try {
      if (!await _client.requestPermission()) return;
      final token = await _client.getToken();
      if (token == null) return;
      await _api.registerDeviceToken(token: token, platform: platform);
      _token = token;
      _refreshSubscription ??= _client.onTokenRefresh.listen((next) => _registerRefreshed(next, platform));
    } catch (error, stackTrace) {
      AppLogger.error('Đăng ký nhận thông báo thất bại', context: 'PushRegistrar', error: error, stackTrace: stackTrace);
    }
  }

  /// Gọi TRƯỚC khi xoá JWT lúc đăng xuất: huỷ đăng ký cần phiên còn sống. Tối đa [_unregisterTimeout]
  /// cho phần gọi máy chủ — mất mạng không được giữ người dùng ở nút "Đăng xuất" cả phút.
  Future<void> unregister() async {
    await _refreshSubscription?.cancel();
    _refreshSubscription = null;
    if (_platform == null) return;
    try {
      await () async {
        final token = _token ?? await _client.getToken();
        _token = null;
        if (token == null) return;
        await _api.unregisterDeviceToken(token);
      }()
          .timeout(_unregisterTimeout);
    } catch (error, stackTrace) {
      AppLogger.error('Huỷ đăng ký nhận thông báo thất bại',
          context: 'PushRegistrar', error: error, stackTrace: stackTrace);
      // Máy chủ chưa xoá được token (offline, quá giờ): xoá token ngay trên máy, nếu không máy vẫn nhận
      // push của tài khoản vừa đăng xuất. Lần gửi sau FCM báo token chết, backend tự xoá dòng.
      await discardOnSessionExpired().timeout(_unregisterTimeout, onTimeout: () {});
    }
  }

  static const _unregisterTimeout = Duration(seconds: 5);

  /// Phiên đã hết hẳn và người dùng vừa mở lại app. Hết phiên mà chưa mở app thì vẫn nhận push như cũ —
  /// chỉ tới lúc này mới thôi. JWT đã mất nên không gọi được DELETE /device-tokens: xoá token ngay trên
  /// máy, lần gửi sau FCM báo token chết và backend tự xoá dòng (spec cổng thông báo Mục 5.1).
  /// Đăng nhập lại thì `register()` lấy token mới. KHÔNG BAO GIỜ ném.
  Future<void> discardOnSessionExpired() async {
    await _refreshSubscription?.cancel();
    _refreshSubscription = null;
    _token = null;
    if (_platform == null) return;
    try {
      await _client.deleteToken();
    } catch (error, stackTrace) {
      AppLogger.error('Xoá token push khi hết phiên thất bại',
          context: 'PushRegistrar', error: error, stackTrace: stackTrace);
    }
  }

  Future<void> _registerRefreshed(String token, String platform) async {
    try {
      await _api.registerDeviceToken(token: token, platform: platform);
      _token = token;
    } catch (error, stackTrace) {
      AppLogger.error('Đăng ký token mới thất bại', context: 'PushRegistrar', error: error, stackTrace: stackTrace);
    }
  }
}

final pushMessagingClientProvider = Provider<PushMessagingClient>((ref) => FirebasePushMessagingClient());

/// Nền tảng gửi lên backend. Web/desktop chưa hỗ trợ push (web cần service worker) → `null`.
final pushPlatformProvider = Provider<String?>((ref) {
  if (kIsWeb) return null;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => null,
  };
});

final pushRegistrarProvider = Provider<PushRegistrar>((ref) {
  return PushRegistrar(
    client: ref.watch(pushMessagingClientProvider),
    api: ref.watch(notificationsApiProvider),
    platform: ref.watch(pushPlatformProvider),
  );
});
