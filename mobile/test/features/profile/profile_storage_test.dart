import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/profile/data/profile_storage.dart';
import 'package:group_expense/features/profile/domain/theme_preference.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';

class MemoryProfileStorage implements ProfileStorage {
  UserProfile? _cached;

  @override
  Future<UserProfile?> readProfile() async => _cached;

  @override
  Future<void> saveProfile(UserProfile profile) async {
    _cached = profile;
  }

  @override
  Future<void> clear() async {
    _cached = null;
  }
}

void main() {
  group('ProfileStorage Unit Tests', () {
    late MemoryProfileStorage storage;

    setUp(() {
      storage = MemoryProfileStorage();
    });

    test('readProfile returns null initially when no cache exists', () async {
      final result = await storage.readProfile();
      expect(result, isNull);
    });

    test('saveProfile persists profile and readProfile retrieves it', () async {
      const profile = UserProfile(
        id: 'u2',
        name: 'Lê Văn C',
        email: 'c@example.com',
        themePreference: ThemePreference.dark,
      );

      await storage.saveProfile(profile);
      final retrieved = await storage.readProfile();

      expect(retrieved, isNotNull);
      expect(retrieved?.name, 'Lê Văn C');
      expect(retrieved?.themePreference, ThemePreference.dark);
    });

    test('clear removes cached profile', () async {
      const profile = UserProfile(id: 'u3', name: 'Test', email: 't@t.com');
      await storage.saveProfile(profile);
      await storage.clear();

      final result = await storage.readProfile();
      expect(result, isNull);
    });
  });
}
