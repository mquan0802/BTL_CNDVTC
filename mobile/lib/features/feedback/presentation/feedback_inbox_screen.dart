import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../domain/feedback.dart';
import 'feedback_inbox_notifier.dart';

/// Kho phản hồi (admin): mới nhất trước, lọc theo sao và nhãn, "Tải thêm" theo cursor.
class FeedbackInboxScreen extends ConsumerStatefulWidget {
  const FeedbackInboxScreen({super.key});

  @override
  ConsumerState<FeedbackInboxScreen> createState() => _FeedbackInboxScreenState();
}

class _FeedbackInboxScreenState extends ConsumerState<FeedbackInboxScreen> {
  FeedbackFilter _filter = (rating: null, tag: null);

  Future<void> _pickTag() async {
    // Bọc trong record để phân biệt "chọn Tất cả" (tag: null) với "đóng sheet" (null).
    final picked = await showModalBottomSheet<({String? tag})>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: const Text('Tất cả nhãn'),
              selected: _filter.tag == null,
              onTap: () => Navigator.of(context).pop((tag: null)),
            ),
            for (final t in feedbackTags)
              ListTile(
                title: Text(t.label),
                selected: _filter.tag == t.key,
                onTap: () => Navigator.of(context).pop((tag: t.key)),
              ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _filter = (rating: _filter.rating, tag: picked.tag));
  }

  Future<void> _loadMore() async {
    try {
      await ref.read(feedbackInboxProvider(_filter).notifier).loadMore();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(userMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = feedbackInboxProvider(_filter);
    final inbox = ref.watch(provider);
    final tag = _filter.tag;

    return Scaffold(
      appBar: AppBar(title: const Text('Phản hồi người dùng')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                for (final rating in <int?>[null, 1, 2, 3, 4, 5])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(rating == null ? 'Tất cả' : '$rating★'),
                      selected: _filter.rating == rating,
                      onSelected: (_) => setState(() => _filter = (rating: rating, tag: _filter.tag)),
                    ),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.label_outline, size: 18),
                  label: Text('Nhãn: ${tag == null ? 'Tất cả' : feedbackTagLabel(tag)}'),
                  onPressed: _pickTag,
                ),
              ],
            ),
          ),
          Expanded(
            child: AsyncValueView<FeedbackInboxState>(
              value: inbox,
              onRetry: () => ref.invalidate(provider),
              data: (state) {
                if (state.items.isEmpty) {
                  return const EmptyStateView(message: 'Chưa có phản hồi nào', icon: Icons.rate_review_outlined);
                }
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(provider.future),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: state.items.length + (state.nextCursor == null ? 0 : 1),
                    itemBuilder: (context, index) {
                      if (index == state.items.length) {
                        return Padding(
                          padding: const EdgeInsets.all(16),
                          child: Center(
                            child: state.loadingMore
                                ? const CircularProgressIndicator()
                                : OutlinedButton(onPressed: _loadMore, child: const Text('Tải thêm')),
                          ),
                        );
                      }
                      return _FeedbackCard(item: state.items[index]);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars(this.rating);

  final int rating;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$rating sao',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 1; i <= 5; i++)
              Icon(i <= rating ? Icons.star_rounded : Icons.star_border_rounded, size: 18, color: Colors.amber),
          ],
        ),
      ),
    );
  }
}

class _TagChips extends StatelessWidget {
  const _TagChips(this.tags);

  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final t in tags)
          Chip(
            label: Text(feedbackTagLabel(t)),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
      ],
    );
  }
}

class _FeedbackCard extends StatelessWidget {
  const _FeedbackCard({required this.item});

  final FeedbackItem item;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    final message = item.message;
    return Card(
      child: InkWell(
        onTap: () => _showDetail(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _Stars(item.rating),
                  const Spacer(),
                  Text(formatActivityTime(item.createdAt), style: small),
                ],
              ),
              if (item.tags.isNotEmpty) ...[const SizedBox(height: 6), _TagChips(item.tags)],
              if (message != null) ...[
                const SizedBox(height: 6),
                Text(message, maxLines: 3, overflow: TextOverflow.ellipsis),
              ],
              const SizedBox(height: 6),
              Text('${item.username} · ${item.email}', style: small),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetail(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Stars(item.rating),
              if (item.tags.isNotEmpty) ...[const SizedBox(height: 8), _TagChips(item.tags)],
              const SizedBox(height: 12),
              SelectableText(item.message ?? '(Không có lời nhắn)'),
              const SizedBox(height: 12),
              Text('${item.username} · ${item.email}', style: Theme.of(context).textTheme.bodySmall),
              Text(formatActivityTime(item.createdAt), style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
