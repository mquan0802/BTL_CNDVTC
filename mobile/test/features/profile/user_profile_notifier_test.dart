import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

void main() {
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
