import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/profile_storage.dart';
import '../domain/user_profile.dart';

class UserProfileNotifier extends AsyncNotifier<UserProfile> {
  @override
  Future<UserProfile> build() async {
    final storage = ref.watch(profileStorageProvider);
    final cached = await storage.readProfile();
    if (cached != null) return cached;

    // Dữ liệu ban đầu mặc định khi chưa có cache
    return const UserProfile(
      id: 'usr_001',
      name: 'Nguyễn Văn A',
      email: 'dtu0707@gmail.com',
      phone: '0987654321',
      avatarUrl: null,
      darkMode: false,
      notificationsEnabled: true,
      currency: 'VNĐ',
      language: 'Tiếng Việt',
    );
  }

  /// Cập nhật thông tin cơ bản của người dùng (tên, sđt, ảnh đại diện) và tự động cache.
  Future<void> updateProfile({
    String? name,
    String? phone,
    String? avatarUrl,
  }) async {
    final current = state.value;
    if (current == null) return;

    final updated = current.copyWith(
      name: name,
      phone: phone,
      avatarUrl: avatarUrl,
    );

    state = AsyncData(updated);
    await ref.read(profileStorageProvider).saveProfile(updated);
  }

  /// Bật/Tắt chế độ tối (Dark mode) và lưu cache.
  Future<void> toggleDarkMode(bool value) async {
    final current = state.value;
    if (current == null) return;

    final updated = current.copyWith(darkMode: value);
    state = AsyncData(updated);
    await ref.read(profileStorageProvider).saveProfile(updated);
  }

  /// Bật/Tắt thông báo và lưu cache.
  Future<void> toggleNotifications(bool value) async {
    final current = state.value;
    if (current == null) return;

    final updated = current.copyWith(notificationsEnabled: value);
    state = AsyncData(updated);
    await ref.read(profileStorageProvider).saveProfile(updated);
  }
}

final userProfileNotifierProvider =
    AsyncNotifierProvider<UserProfileNotifier, UserProfile>(
  UserProfileNotifier.new,
);
