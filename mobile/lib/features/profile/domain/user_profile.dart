import 'dart:convert';

import 'theme_preference.dart';

/// Model đại diện cho thông tin hồ sơ và tùy chọn của người dùng.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    this.avatarUrl,
    this.themePreference = ThemePreference.system,
    this.currency = 'VNĐ',
    this.language = 'Tiếng Việt',
    this.isAdmin = false,
  });

  final String id;
  final String name;
  final String email;
  final String? avatarUrl;
  final ThemePreference themePreference;
  final String currency;
  final String language;
  final bool isAdmin;

  /// Tạo bản sao với một số thuộc tính được thay đổi.
  UserProfile copyWith({
    String? id,
    String? name,
    String? email,
    String? avatarUrl,
    ThemePreference? themePreference,
    String? currency,
    String? language,
    bool? isAdmin,
  }) {
    return UserProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      themePreference: themePreference ?? this.themePreference,
      currency: currency ?? this.currency,
      language: language ?? this.language,
      isAdmin: isAdmin ?? this.isAdmin,
    );
  }

  /// Chuyển đổi thành Map để lưu trữ JSON.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'avatarUrl': avatarUrl,
      'themePreference': themePreference.name,
      'currency': currency,
      'language': language,
      'isAdmin': isAdmin,
    };
  }

  /// Khởi tạo từ Map (JSON).
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String? ?? 'user-demo-id',
      name: json['name'] as String? ?? 'Người dùng Demo',
      email: json['email'] as String? ?? 'demo@example.com',
      avatarUrl: json['avatarUrl'] as String?,
      themePreference: _readThemePreference(json),
      currency: json['currency'] as String? ?? 'VNĐ',
      language: json['language'] as String? ?? 'Tiếng Việt',
      isAdmin: json['isAdmin'] as bool? ?? false,
    );
  }

  /// Bản cache trước khi có "Theo hệ thống" chỉ lưu `darkMode: bool`: giữ nguyên giao
  /// diện người dùng đang thấy thay vì đổi họ sang theo máy.
  static ThemePreference _readThemePreference(Map<String, dynamic> json) {
    final stored = json['themePreference'];
    if (stored is String) return ThemePreference.fromName(stored);

    final legacyDarkMode = json['darkMode'];
    if (legacyDarkMode is bool) {
      return legacyDarkMode ? ThemePreference.dark : ThemePreference.light;
    }
    return ThemePreference.system;
  }

  String toJsonString() => jsonEncode(toJson());

  factory UserProfile.fromJsonString(String source) =>
      UserProfile.fromJson(jsonDecode(source) as Map<String, dynamic>);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UserProfile &&
        other.id == id &&
        other.name == name &&
        other.email == email &&
        other.avatarUrl == avatarUrl &&
        other.themePreference == themePreference &&
        other.currency == currency &&
        other.language == language &&
        other.isAdmin == isAdmin;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      name,
      email,
      avatarUrl,
      themePreference,
      currency,
      language,
      isAdmin,
    );
  }
}
