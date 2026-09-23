import 'dart:convert';

/// Model đại diện cho thông tin hồ sơ và tùy chọn của người dùng.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    this.avatarUrl,
    this.darkMode = false,
    this.notificationsEnabled = true,
    this.currency = 'VNĐ',
    this.language = 'Tiếng Việt',
  });

  final String id;
  final String name;
  final String email;
  final String? phone;
  final String? avatarUrl;
  final bool darkMode;
  final bool notificationsEnabled;
  final String currency;
  final String language;

  /// Tạo bản sao với một số thuộc tính được thay đổi.
  UserProfile copyWith({
    String? id,
    String? name,
    String? email,
    String? phone,
    String? avatarUrl,
    bool? darkMode,
    bool? notificationsEnabled,
    String? currency,
    String? language,
  }) {
    return UserProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      darkMode: darkMode ?? this.darkMode,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      currency: currency ?? this.currency,
      language: language ?? this.language,
    );
  }

  /// Chuyển đổi thành Map để lưu trữ JSON.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
      'avatarUrl': avatarUrl,
      'darkMode': darkMode,
      'notificationsEnabled': notificationsEnabled,
      'currency': currency,
      'language': language,
    };
  }

  /// Khởi tạo từ Map (JSON).
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String? ?? 'user-demo-id',
      name: json['name'] as String? ?? 'Người dùng Demo',
      email: json['email'] as String? ?? 'demo@example.com',
      phone: json['phone'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      darkMode: json['darkMode'] as bool? ?? false,
      notificationsEnabled: json['notificationsEnabled'] as bool? ?? true,
      currency: json['currency'] as String? ?? 'VNĐ',
      language: json['language'] as String? ?? 'Tiếng Việt',
    );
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
        other.phone == phone &&
        other.avatarUrl == avatarUrl &&
        other.darkMode == darkMode &&
        other.notificationsEnabled == notificationsEnabled &&
        other.currency == currency &&
        other.language == language;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      name,
      email,
      phone,
      avatarUrl,
      darkMode,
      notificationsEnabled,
      currency,
      language,
    );
  }
}
