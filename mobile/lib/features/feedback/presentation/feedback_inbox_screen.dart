import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../domain/feedback.dart';
import 'feedback_inbox_notifier.dart';
import '../../../core/widgets/snack_bar_now.dart';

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
      if (mounted) ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(userMessage(e))));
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
  const _Stars(this.rating, {this.size = 18});

  final int rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$rating sao',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 1; i <= 5; i++)
              Icon(i <= rating ? Icons.star_rounded : Icons.star_border_rounded, size: size, color: Colors.amber),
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
      showDragHandle: true,
      builder: (context) => _FeedbackDetail(item: item),
    );
  }
}

class _FeedbackDetail extends StatelessWidget {
  const _FeedbackDetail({required this.item});

  final FeedbackItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final sectionTitle = theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant);
    final message = item.message;
    final name = item.username.trim();

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                    child: Text(name.isEmpty ? '?' : name[0].toUpperCase()),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.username, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                        Text(item.email, style: muted, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _Stars(item.rating, size: 24),
                    const SizedBox(width: 8),
                    Text('${item.rating}/5', style: theme.textTheme.titleSmall),
                    const Spacer(),
                    Text(formatDateTimeForDisplay(item.createdAt), style: muted),
                  ],
                ),
              ),
              if (item.tags.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('Nhãn', style: sectionTitle),
                const SizedBox(height: 6),
                _TagChips(item.tags),
              ],
              const SizedBox(height: 16),
              Text('Lời nhắn', style: sectionTitle),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  border: Border.all(color: scheme.outlineVariant),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: message == null
                    ? Text('Người dùng không để lại lời nhắn',
                        style: muted?.copyWith(fontStyle: FontStyle.italic))
                    : SelectableText(message, style: theme.textTheme.bodyMedium?.copyWith(height: 1.5)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
