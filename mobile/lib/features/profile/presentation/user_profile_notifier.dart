import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/offline/cache/saved_image.dart';
import '../../../core/offline/storage/local_store.dart';
import '../data/profile_service.dart';
import '../data/profile_storage.dart';
import '../domain/theme_preference.dart';
import '../domain/user_profile.dart';

class UserProfileNotifier extends AsyncNotifier<UserProfile> {
  @override
  Future<UserProfile> build() async {
    final storage = ref.watch(profileStorageProvider);
    final cached = await storage.readProfile();

    if (cached != null) {
      // Có cache: hiện ngay, rồi âm thầm đồng bộ với server ở nền.
      unawaited(_refreshFromServer(cached));
      return cached;
    }

    // Chưa có cache (lần đầu mở app): phải chờ server trả về.
    return _fetchAndCache(null);
  }

  /// Lấy hồ sơ mới nhất từ server và ghi đè cache.
  ///
  /// Đọc `state` SAU khi server trả về: lúc build() mới gọi hàm này, state chưa có
  /// giá trị — ghép vào đó sẽ xóa các tùy chọn chỉ lưu trên máy (giao diện...). Đọc muộn
  /// cũng giữ được thay đổi người dùng vừa làm trong lúc chờ mạng. [cached] là bản đọc
  /// từ máy, dùng khi state vẫn chưa kịp có.
  Future<UserProfile> _fetchAndCache(UserProfile? cached) async {
    final service = ref.read(profileServiceProvider);
    final data = ref.read(profileStorageProvider);

    final remote = await service.getOwnProfile();
    // `unwrapPrevious`: sau `invalidate` (đổi phiên), state đang tải vẫn mang hồ sơ của phiên trước.
    final updated = _mergeServerData(state.unwrapPrevious().value ?? cached, remote);
    await data.saveProfile(updated);
    return updated;
  }

  Future<void> _refreshFromServer(UserProfile cached) async {
    try {
      final updated = await _fetchAndCache(cached);
      state = AsyncData(updated);
    } catch (e) {
      // Mất mạng lúc đồng bộ nền không nên chặn UI đang hiện dữ liệu cache.
      AppLogger.error('Lỗi đồng bộ hồ sơ từ server', context: 'UserProfileNotifier', error: e);
    }
  }

  /// Cập nhật tên và/hoặc ảnh đại diện lên server, rồi cập nhật cache.
  Future<void> updateProfile({
    String? name,
    String? avatarUrl,
  }) async {
    final current = state.value;
    if (current == null) return;

    final service = ref.read(profileServiceProvider);
    final remote = await service.updateProfile(
      displayName: name,
      avatarUrl: avatarUrl,
    );

    final updated = _mergeServerData(current, remote);
    state = AsyncData(updated);
    await ref.read(profileStorageProvider).saveProfile(updated);
  }

  /// Đổi giao diện sáng/tối/theo hệ thống và lưu cache. App đổi theme ngay vì
  /// `main.dart` theo dõi provider này.
  Future<void> setThemePreference(ThemePreference value) async {
    final current = state.value;
    if (current == null) return;

    final updated = current.copyWith(themePreference: value);
    state = AsyncData(updated);
    await ref.read(profileStorageProvider).saveProfile(updated);
  }

  /// Bật/Tắt thông báo và lưu cache.
  /// Ghép dữ liệu server (`id`, `displayName`, `email`, `avatarUrl`) vào
  /// profile hiện có, giữ nguyên các tuỳ chọn chỉ lưu local (giao diện,
  /// tiền tệ, ngôn ngữ). Các tuỳ chọn này nằm trong cache hồ sơ của từng tài khoản (đăng nhập mới
  /// là xóa), nên hồ sơ hiện có thuộc tài khoản KHÁC thì bắt đầu từ bản trắng.
  UserProfile _mergeServerData(UserProfile? current, Map<String, dynamic> remote) {
    final remoteId = remote['id'] as String?;
    final base = current != null && (remoteId == null || current.id == remoteId)
        ? current
        : const UserProfile(id: '', name: '', email: '');

    return UserProfile(
      id: remoteId ?? base.id,
      name: remote['displayName'] as String? ?? base.name,
      email: remote['email'] as String? ?? base.email,
      // Gán thẳng (kể cả null — đã gỡ ảnh): `copyWith` không xóa được về null.
      avatarUrl: remote.containsKey('avatarUrl') ? remote['avatarUrl'] as String? : base.avatarUrl,
      themePreference: base.themePreference,
      currency: base.currency,
      language: base.language,
      isAdmin: remote['isAdmin'] as bool? ?? base.isAdmin,
    );
  }
}

final userProfileNotifierProvider =
    AsyncNotifierProvider<UserProfileNotifier, UserProfile>(
  UserProfileNotifier.new,
);

/// Byte ảnh đại diện của chính mình lưu trong Hive để hiện được khi offline. Nằm trong box
/// `api_cache` nên đổi phiên đăng nhập (`clearAll`) là xóa. Xem [loadSavedImage].
final savedAvatarProvider = FutureProvider<Uint8List?>((ref) async {
  final profile = ref.watch(userProfileNotifierProvider.select((s) => (loaded: s.hasValue, url: s.value?.avatarUrl)));
  // Hồ sơ chưa tải xong thì chưa biết có ảnh hay không — không được coi là "không có ảnh" mà xóa bản lưu.
  if (!profile.loaded) return null;
  return loadSavedImage(ref, box: Boxes.apiCache, key: 'image|avatar', url: profile.url);
});
