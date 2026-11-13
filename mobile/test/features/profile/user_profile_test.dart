import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/profile/domain/theme_preference.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';

void main() {
  group('UserProfile Model Tests', () {
    const sampleProfile = UserProfile(
      id: 'u1',
      name: 'Nguyễn Văn A',
      email: 'a@example.com',
      avatarUrl: 'https://example.com/avatar.png',
      themePreference: ThemePreference.light,
      currency: 'VNĐ',
      language: 'Tiếng Việt',
    );

    test('toJson and fromJson cycle retains all fields correctly', () {
      final json = sampleProfile.toJson();
      final restored = UserProfile.fromJson(json);

      expect(restored.id, sampleProfile.id);
      expect(restored.name, sampleProfile.name);
      expect(restored.email, sampleProfile.email);
      expect(restored.avatarUrl, sampleProfile.avatarUrl);
      expect(restored.themePreference, sampleProfile.themePreference);
      expect(restored.currency, sampleProfile.currency);
      expect(restored.language, sampleProfile.language);
      expect(restored, equals(sampleProfile));
    });

    test('copyWith updates specified attributes without altering others', () {
      final updated = sampleProfile.copyWith(
        name: 'Trần Thị B',
        themePreference: ThemePreference.dark,
      );

      expect(updated.name, 'Trần Thị B');
      expect(updated.themePreference, ThemePreference.dark);
      expect(updated.email, sampleProfile.email);
    });

    test('toJsonString and fromJsonString handle string serialization', () {
      final jsonStr = sampleProfile.toJsonString();
      final restored = UserProfile.fromJsonString(jsonStr);

      expect(restored, equals(sampleProfile));
    });

    test('isAdmin mặc định false và đi qua được vòng toJson/fromJson', () {
      expect(sampleProfile.isAdmin, isFalse);

      final admin = sampleProfile.copyWith(isAdmin: true);
      final restored = UserProfile.fromJson(admin.toJson());

      expect(restored.isAdmin, isTrue);
      expect(restored, equals(admin));
      expect(restored == sampleProfile, isFalse);
    });
  });

  group('UserProfile.themePreference', () {
    Map<String, dynamic> cached(Map<String, dynamic> extra) => {
          'id': 'u1',
          'name': 'Nguyễn Văn A',
          'email': 'a@example.com',
          ...extra,
        };

    test('hồ sơ mới mặc định theo hệ thống', () {
      const profile = UserProfile(id: 'u1', name: 'A', email: 'a@example.com');

      expect(profile.themePreference, ThemePreference.system);
      expect(UserProfile.fromJson(cached({})).themePreference, ThemePreference.system);
    });

    test('cache cũ chỉ có darkMode giữ nguyên giao diện người dùng đang thấy', () {
      expect(UserProfile.fromJson(cached({'darkMode': true})).themePreference, ThemePreference.dark);
      expect(UserProfile.fromJson(cached({'darkMode': false})).themePreference, ThemePreference.light);
    });

    test('themePreference đã lưu được ưu tiên hơn darkMode cũ', () {
      final profile = UserProfile.fromJson(cached({'themePreference': 'system', 'darkMode': true}));

      expect(profile.themePreference, ThemePreference.system);
    });

    test('giá trị lạ trong cache rơi về theo hệ thống', () {
      final profile = UserProfile.fromJson(cached({'themePreference': 'sepia'}));

      expect(profile.themePreference, ThemePreference.system);
    });

    test('toJson ghi themePreference, không còn ghi darkMode', () {
      final json = const UserProfile(
        id: 'u1',
        name: 'A',
        email: 'a@example.com',
        themePreference: ThemePreference.dark,
      ).toJson();

      expect(json['themePreference'], 'dark');
      expect(json.containsKey('darkMode'), isFalse);
    });
  });
}
