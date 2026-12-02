import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/card_back_button.dart';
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
            tags: [
              for (final t in feedbackTags)
                if (_tags.contains(t.key)) t.key
            ],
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
    final scheme = Theme.of(context).colorScheme;
    final page = pageColor(scheme);
    final canSend = _rating > 0 && !_sending && !offline;
    const sectionTitle = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);
    final canPop = Navigator.of(context).canPop();

    return Scaffold(
      backgroundColor: page,
      appBar: AppBar(
        backgroundColor: page,
        centerTitle: false,
        leading: canPop ? const CardBackButton() : null,
        leadingWidth: 56,
        titleSpacing: canPop ? 4 : 20,
        title: const Text('Phản hồi & đánh giá', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      ),
      // Nút Gửi ghim dưới đáy, luôn trong tầm tay dù lời nhắn dài.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: canSend ? _send : null,
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              child: _sending
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Gửi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          if (offline)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text('Đang offline — cần có mạng để gửi phản hồi.', style: TextStyle(color: scheme.error)),
            ),
          _Section(
            children: [
              const Text('Bạn đánh giá ứng dụng thế nào?', style: sectionTitle),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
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
            ],
          ),
          const SizedBox(height: 12),
          _Section(
            children: [
              const Text('Vấn đề bạn gặp (tùy chọn)', style: sectionTitle),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in feedbackTags)
                    _TagPill(
                      label: t.label,
                      selected: _tags.contains(t.key),
                      onTap: _sending
                          ? null
                          : () => setState(() => _tags.contains(t.key) ? _tags.remove(t.key) : _tags.add(t.key)),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          _Section(
            children: [
              TextField(
                controller: _message,
                enabled: !_sending,
                maxLength: 1000,
                minLines: 5,
                maxLines: 8,
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Lời nhắn (tùy chọn)',
                  hintStyle: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant),
                  filled: true,
                  fillColor: page,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: scheme.primary),
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Một khối nội dung: thẻ trắng bo góc nổi trên nền trang.
class _Section extends StatelessWidget {
  const _Section({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: cardDecoration(Theme.of(context).colorScheme),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );
}

/// Nhãn chọn được dạng viên thuốc: chưa chọn viền xám nhạt; đã chọn nền nhạt + viền + chữ màu chủ đạo.
class _TagPill extends StatelessWidget {
  const _TagPill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? tintColor(scheme) : cardColor(scheme),
        shape: StadiumBorder(
          side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant.withValues(alpha: 0.7)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? scheme.primary : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
