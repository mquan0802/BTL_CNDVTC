import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';

void main() {
  group('UserProfile Model Tests', () {
    const sampleProfile = UserProfile(
      id: 'u1',
      name: 'Nguyễn Văn A',
      email: 'a@example.com',
      avatarUrl: 'https://example.com/avatar.png',
      darkMode: false,
      notificationsEnabled: true,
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
      expect(restored.darkMode, sampleProfile.darkMode);
      expect(restored.notificationsEnabled, sampleProfile.notificationsEnabled);
      expect(restored.currency, sampleProfile.currency);
      expect(restored.language, sampleProfile.language);
      expect(restored, equals(sampleProfile));
    });

    test('copyWith updates specified attributes without altering others', () {
      final updated = sampleProfile.copyWith(
        name: 'Trần Thị B',
        darkMode: true,
      );

      expect(updated.name, 'Trần Thị B');
      expect(updated.darkMode, true);
      expect(updated.email, sampleProfile.email);
      expect(updated.notificationsEnabled, sampleProfile.notificationsEnabled);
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
}
