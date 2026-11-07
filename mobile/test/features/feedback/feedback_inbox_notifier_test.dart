import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/feedback/data/feedback_service.dart';
import 'package:group_expense/features/feedback/domain/feedback.dart';
import 'package:group_expense/features/feedback/presentation/feedback_inbox_notifier.dart';

FeedbackItem _item(String id) => FeedbackItem(
      id: id,
      rating: 1,
      tags: const ['BUG'],
      message: null,
      createdAt: DateTime.utc(2026, 11, 8),
      username: 'An',
      email: 'an@x.com',
    );

/// Hai trang: không cursor → [a, b] + 'c1'; cursor 'c1' → [c] + hết.
class _PagedService extends FeedbackService {
  _PagedService() : super(dio: Dio());

  final calls = <String>[];

  @override
  Future<FeedbackPage> list({int? rating, String? tag, String? cursor, int limit = 20}) async {
    calls.add('rating=$rating tag=$tag cursor=$cursor');
    return cursor == null
        ? FeedbackPage(items: [_item('a'), _item('b')], nextCursor: 'c1')
        : FeedbackPage(items: [_item('c')], nextCursor: null);
  }
}

void main() {
  test('tải trang đầu đúng bộ lọc, loadMore nối trang sau rồi dừng khi hết cursor', () async {
    final service = _PagedService();
    final container = ProviderContainer(overrides: [feedbackServiceProvider.overrideWithValue(service)]);
    addTearDown(container.dispose);
    const FeedbackFilter filter = (rating: 1, tag: 'BUG');
    final provider = feedbackInboxProvider(filter);
    container.listen(provider, (_, __) {});

    final first = await container.read(provider.future);
    expect(first.items.map((f) => f.id), ['a', 'b']);
    expect(first.nextCursor, 'c1');

    await container.read(provider.notifier).loadMore();
    final second = container.read(provider).requireValue;
    expect(second.items.map((f) => f.id), ['a', 'b', 'c']);
    expect(second.nextCursor, isNull);

    await container.read(provider.notifier).loadMore(); // hết trang: không gọi API nữa
    expect(service.calls, ['rating=1 tag=BUG cursor=null', 'rating=1 tag=BUG cursor=c1']);
  });
}
