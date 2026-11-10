import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/feedback_service.dart';
import '../domain/feedback.dart';

class FeedbackInboxState {
  const FeedbackInboxState({required this.items, required this.nextCursor, this.loadingMore = false});

  final List<FeedbackItem> items;
  final String? nextCursor;
  final bool loadingMore;
}

/// Kho phản hồi theo một bộ lọc — mẫu của `NotificationInboxNotifier`. Đổi bộ lọc = khoá family mới =
/// tải lại từ đầu; cursor của bộ lọc cũ không bao giờ bị dùng cho bộ lọc mới.
class FeedbackInboxNotifier extends AsyncNotifier<FeedbackInboxState> {
  FeedbackInboxNotifier(this.filter);

  final FeedbackFilter filter;

  @override
  Future<FeedbackInboxState> build() async {
    final page = await ref.watch(feedbackServiceProvider).list(rating: filter.rating, tag: filter.tag);
    return FeedbackInboxState(items: page.items, nextCursor: page.nextCursor);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || current.nextCursor == null || current.loadingMore) return;
    state = AsyncData(FeedbackInboxState(items: current.items, nextCursor: current.nextCursor, loadingMore: true));
    try {
      final page = await ref
          .read(feedbackServiceProvider)
          .list(rating: filter.rating, tag: filter.tag, cursor: current.nextCursor);
      if (!ref.mounted) return;
      state = AsyncData(FeedbackInboxState(items: [...current.items, ...page.items], nextCursor: page.nextCursor));
    } catch (_) {
      if (ref.mounted) state = AsyncData(current);
      rethrow;
    }
  }
}

/// autoDispose: rời màn là bỏ; mở lại là tải lại từ đầu.
final feedbackInboxProvider =
    AsyncNotifierProvider.autoDispose.family<FeedbackInboxNotifier, FeedbackInboxState, FeedbackFilter>(
  FeedbackInboxNotifier.new,
);
