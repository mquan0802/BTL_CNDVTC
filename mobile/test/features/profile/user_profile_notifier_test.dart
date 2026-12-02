import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/features/profile/data/profile_service.dart';
import 'package:group_expense/features/profile/data/profile_storage.dart';
import 'package:group_expense/features/profile/domain/theme_preference.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

class _MemoryProfileStorage implements ProfileStorage {
  _MemoryProfileStorage(this._profile);

  UserProfile? _profile;

  @override
  Future<UserProfile?> readProfile() async => _profile;

  @override
  Future<void> saveProfile(UserProfile profile) async => _profile = profile;

  @override
  Future<void> clear() async => _profile = null;
}

class _ServerProfileService implements ProfileService {
  @override
  Future<Map<String, dynamic>> getOwnProfile() async => {
        'id': 'u1',
        'displayName': 'Tên mới từ server',
        'email': 'a@example.com',
        'avatarUrl': null,
        'isAdmin': false,
      };

  @override
  Future<Map<String, dynamic>> updateProfile({String? displayName, String? avatarUrl}) =>
      throw UnimplementedError();
}

/// Lần gọi đầu trả hồ sơ A; các lần sau chờ [nextUser] rồi trả hồ sơ B (không có ảnh).
class _SwitchingProfileService implements ProfileService {
  final nextUser = Completer<void>();
  var _calls = 0;

  @override
  Future<Map<String, dynamic>> getOwnProfile() async {
    if (_calls++ == 0) {
      return {'id': 'a', 'displayName': 'A', 'email': 'a@x.vn', 'avatarUrl': 'https://img/a.png', 'isAdmin': true};
    }
    await nextUser.future;
    return {'id': 'b', 'displayName': 'B', 'email': 'b@x.vn', 'avatarUrl': null, 'isAdmin': false};
  }

  @override
  Future<Map<String, dynamic>> updateProfile({String? displayName, String? avatarUrl}) =>
      throw UnimplementedError();
}

void main() {
  test('đổi tài khoản: lúc hồ sơ mới đang tải thì chưa biết chủ hàng đợi; B không thừa hưởng ảnh/giao diện của A',
      () async {
    final storage = _MemoryProfileStorage(const UserProfile(
      id: 'a',
      name: 'A',
      email: 'a@x.vn',
      avatarUrl: 'https://img/a.png',
      themePreference: ThemePreference.dark,
    ));
    final service = _SwitchingProfileService();
    final userIdReader = Provider((ref) => () => readCurrentUserId(ref));
    final container = ProviderContainer(
      overrides: [
        profileStorageProvider.overrideWithValue(storage),
        profileServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    container.listen(userProfileNotifierProvider, (_, __) {});

    await container.read(userProfileNotifierProvider.future);
    expect(await container.read(userIdReader)(), 'a');

    // Như `_resetProfileForNewSession`: xóa cache rồi invalidate.
    await storage.clear();
    container.invalidate(userProfileNotifierProvider);
    final next = container.read(userProfileNotifierProvider.future);
    expect(await container.read(userIdReader)(), isNull);

    service.nextUser.complete();
    final b = await next;
    expect(b.id, 'b');
    expect(b.avatarUrl, isNull);
    expect(b.isAdmin, isFalse);
    expect(b.themePreference, ThemePreference.system);
    expect(await container.read(userIdReader)(), 'b');
  });

  test('mở app với hồ sơ đã lưu: đồng bộ server ở nền không xóa lựa chọn giao diện', () async {
    final storage = _MemoryProfileStorage(
      const UserProfile(id: 'u1', name: 'Tên cũ', email: 'a@example.com', themePreference: ThemePreference.dark),
    );
    final container = ProviderContainer(
      overrides: [
        profileStorageProvider.overrideWithValue(storage),
        profileServiceProvider.overrideWithValue(_ServerProfileService()),
      ],
    );
    addTearDown(container.dispose);
    container.listen(userProfileNotifierProvider, (_, __) {});

    final opened = await container.read(userProfileNotifierProvider.future);
    expect(opened.themePreference, ThemePreference.dark);

    // Chờ lượt đồng bộ nền ghép dữ liệu server vào.
    for (var i = 0; i < 20 && container.read(userProfileNotifierProvider).value?.name != 'Tên mới từ server'; i++) {
      await Future<void>.delayed(Duration.zero);
    }

    final refreshed = container.read(userProfileNotifierProvider).value!;
    expect(refreshed.name, 'Tên mới từ server');
    expect(refreshed.themePreference, ThemePreference.dark);
    expect((await storage.readProfile())!.themePreference, ThemePreference.dark);
  });
}
