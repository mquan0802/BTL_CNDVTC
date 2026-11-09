import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/feedback/domain/feedback.dart';

void main() {
  test('feedbackTags khớp contracts/feedback-tags.json — backend kiểm cùng tệp', () {
    final contract = jsonDecode(File('../contracts/feedback-tags.json').readAsStringSync()) as List;
    expect(
      [for (final t in feedbackTags) {'key': t.key, 'label': t.label}],
      [for (final t in contract) Map<String, dynamic>.from(t as Map)],
    );
  });

  test('feedbackTagLabel: mã quen thì ra tên, mã lạ thì ra chính mã', () {
    expect(feedbackTagLabel('BUG'), 'Lỗi app');
    expect(feedbackTagLabel('NEW_TAG'), 'NEW_TAG');
  });

  test('FeedbackPage.fromJson đọc đủ trường, message null, nhãn lạ vẫn giữ', () {
    final page = FeedbackPage.fromJson({
      'items': [
        {
          'id': 'f1',
          'rating': 2,
          'tags': ['SLOW', 'NEW_TAG'],
          'message': null,
          'createdAt': '2026-11-08T10:00:00.000Z',
          'user': {'id': 'u1', 'username': 'An', 'email': 'an@x.com'},
        },
      ],
      'nextCursor': 'abc',
    });

    final item = page.items.single;
    expect(item.id, 'f1');
    expect(item.rating, 2);
    expect(item.tags, ['SLOW', 'NEW_TAG']);
    expect(item.message, isNull);
    expect(item.createdAt, DateTime.utc(2026, 11, 8, 10));
    expect(item.username, 'An');
    expect(item.email, 'an@x.com');
    expect(page.nextCursor, 'abc');
  });
}
