/// Nhãn phản hồi — phải khớp `contracts/feedback-tags.json` (có test). Gửi và lưu bằng `key`.
const feedbackTags = <({String key, String label})>[
  (key: 'BUG', label: 'Lỗi app'),
  (key: 'POOR_UX', label: 'Trải nghiệm chưa tốt'),
  (key: 'SLOW', label: 'App chạy chậm'),
  (key: 'FEATURE_REQUEST', label: 'Đề xuất tính năng'),
  (key: 'PRAISE', label: 'Khen ngợi'),
  (key: 'OTHER', label: 'Khác'),
];

/// Backend thêm nhãn trước khi app cập nhật thì vẫn hiện được — bằng chính mã nhãn.
String feedbackTagLabel(String key) {
  for (final t in feedbackTags) {
    if (t.key == key) return t.label;
  }
  return key;
}

/// Bộ lọc của kho phản hồi; `null` = không lọc. Record nên so sánh theo giá trị — dùng làm khoá family được.
typedef FeedbackFilter = ({int? rating, String? tag});

class FeedbackItem {
  const FeedbackItem({
    required this.id,
    required this.rating,
    required this.tags,
    required this.message,
    required this.createdAt,
    required this.username,
    required this.email,
  });

  final String id;
  final int rating;
  final List<String> tags;
  final String? message;
  final DateTime createdAt;
  final String username;
  final String email;

  factory FeedbackItem.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>;
    return FeedbackItem(
      id: json['id'] as String,
      rating: json['rating'] as int,
      tags: [for (final t in json['tags'] as List<dynamic>? ?? const []) '$t'],
      message: json['message'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      username: user['username'] as String,
      email: user['email'] as String,
    );
  }
}

class FeedbackPage {
  const FeedbackPage({required this.items, required this.nextCursor});

  final List<FeedbackItem> items;
  final String? nextCursor;

  factory FeedbackPage.fromJson(Map<String, dynamic> json) => FeedbackPage(
        items: (json['items'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(FeedbackItem.fromJson)
            .toList(),
        nextCursor: json['nextCursor'] as String?,
      );
}
