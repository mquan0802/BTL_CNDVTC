import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/offline/cache/network_status.dart';
import '../data/feedback_service.dart';
import '../domain/feedback.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Người dùng gửi phản hồi: số sao (bắt buộc), nhãn (tùy chọn, nhiều), lời nhắn (tùy chọn). Cần có mạng.
class FeedbackFormScreen extends ConsumerStatefulWidget {
  const FeedbackFormScreen({super.key});

  @override
  ConsumerState<FeedbackFormScreen> createState() => _FeedbackFormScreenState();
}

class _FeedbackFormScreenState extends ConsumerState<FeedbackFormScreen> {
  final _message = TextEditingController();
  final _tags = <String>{};
  int _rating = 0;
  bool _sending = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    // Khoá nút ngay từ cú bấm đầu để không gửi trùng.
    setState(() => _sending = true);
    try {
      await ref.read(feedbackServiceProvider).submit(
            rating: _rating,
            tags: [for (final t in feedbackTags) if (_tags.contains(t.key)) t.key],
            message: _message.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBarNow(const SnackBar(content: Text('Cảm ơn bạn đã góp ý')));
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(userMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;
    final theme = Theme.of(context);
    final canSend = _rating > 0 && !_sending && !offline;

    return Scaffold(
      appBar: AppBar(title: const Text('Phản hồi & đánh giá')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (offline)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text('Đang offline — cần có mạng để gửi phản hồi.', style: TextStyle(color: theme.colorScheme.error)),
            ),
          Text('Bạn đánh giá ứng dụng thế nào?', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  key: ValueKey('star-$i'),
                  tooltip: '$i sao',
                  iconSize: 40,
                  onPressed: _sending ? null : () => setState(() => _rating = i),
                  icon: Icon(
                    i <= _rating ? Icons.star_rounded : Icons.star_border_rounded,
                    color: Colors.amber,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Vấn đề bạn gặp (tùy chọn)', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          // Lưới 2 cột đều nhau — nhãn dài ngắn khác nhau xếp theo Wrap tự do trông lởm chởm.
          LayoutBuilder(
            builder: (context, constraints) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in feedbackTags)
                  SizedBox(
                    width: ((constraints.maxWidth - 8) / 2).floorToDouble(),
                    child: FilterChip(
                      label: Text(t.label, overflow: TextOverflow.ellipsis),
                      selected: _tags.contains(t.key),
                      onSelected: _sending
                          ? null
                          : (selected) => setState(() => selected ? _tags.add(t.key) : _tags.remove(t.key)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _message,
            enabled: !_sending,
            maxLength: 1000,
            minLines: 4,
            maxLines: 8,
            decoration: const InputDecoration(
              labelText: 'Lời nhắn (tùy chọn)',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: canSend ? _send : null,
            child: _sending
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Gửi'),
          ),
        ],
      ),
    );
  }
}
