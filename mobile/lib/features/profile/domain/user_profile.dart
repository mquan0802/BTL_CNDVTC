import 'dart:convert';

/// Model đại diện cho thông tin hồ sơ và tùy chọn của người dùng.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    this.avatarUrl,
    this.darkMode = false,
    this.notificationsEnabled = true,
    this.currency = 'VNĐ',
    this.language = 'Tiếng Việt',
    this.isAdmin = false,
  });

  final String id;
  final String name;
  final String email;
  final String? avatarUrl;
  final bool darkMode;
  final bool notificationsEnabled;
  final String currency;
  final String language;
  final bool isAdmin;

  /// Tạo bản sao với một số thuộc tính được thay đổi.
  UserProfile copyWith({
    String? id,
    String? name,
    String? email,
    String? avatarUrl,
    bool? darkMode,
    bool? notificationsEnabled,
    String? currency,
    String? language,
    bool? isAdmin,
  }) {
    return UserProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      darkMode: darkMode ?? this.darkMode,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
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
      'darkMode': darkMode,
      'notificationsEnabled': notificationsEnabled,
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
      darkMode: json['darkMode'] as bool? ?? false,
      notificationsEnabled: json['notificationsEnabled'] as bool? ?? true,
      currency: json['currency'] as String? ?? 'VNĐ',
      language: json['language'] as String? ?? 'Tiếng Việt',
      isAdmin: json['isAdmin'] as bool? ?? false,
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
        other.avatarUrl == avatarUrl &&
        other.darkMode == darkMode &&
        other.notificationsEnabled == notificationsEnabled &&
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
      darkMode,
      notificationsEnabled,
      currency,
      language,
      isAdmin,
    );
  }
}
