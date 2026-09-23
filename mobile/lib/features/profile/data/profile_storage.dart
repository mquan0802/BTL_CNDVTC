import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/user_profile.dart';

abstract class ProfileStorage {
  Future<UserProfile?> readProfile();
  Future<void> saveProfile(UserProfile profile);
  Future<void> clear();
}

class SecureProfileStorage implements ProfileStorage {
  SecureProfileStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                resetOnError: true,
              ),
            );

  static const _profileKey = 'user_profile_cache';
  final FlutterSecureStorage _storage;

  @override
  Future<UserProfile?> readProfile() async {
    try {
      final rawJson = await _storage.read(key: _profileKey);
      if (rawJson == null || rawJson.isEmpty) return null;
      return UserProfile.fromJsonString(rawJson);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveProfile(UserProfile profile) async {
    try {
      await _storage.write(key: _profileKey, value: profile.toJsonString());
    } catch (_) {}
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _profileKey);
    } catch (_) {}
  }
}

final profileStorageProvider = Provider<ProfileStorage>((ref) {
  return SecureProfileStorage();
});
