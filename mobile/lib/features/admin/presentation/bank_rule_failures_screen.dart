import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/network_status.dart';
import '../data/bank_rules_admin_service.dart';
import '../domain/failure_diagnosis.dart';
import 'bank_rule_form_screen.dart';
import '../../../core/widgets/snack_bar_now.dart';

final _failuresProvider = FutureProvider.autoDispose.family<List<BankEventFailureItem>, String>(
  (ref, ruleId) {
    ref.refetchOnReconnect();
    return ref.watch(bankRulesAdminServiceProvider).failures(ruleId);
  },
);

/// Spec Mục 10.2: admin đọc rawText thật (mẫu mới ngân hàng vừa đổi sang), sửa quy tắc, rồi Xử lý lại.
/// Xử lý lại an toàn tự nhiên — mỗi sự kiện đi lại đúng đường đối soát, trạng thái cuối không bao giờ đổi.
class BankRuleFailuresScreen extends ConsumerStatefulWidget {
  const BankRuleFailuresScreen({required this.rule, super.key});

  final BankRule rule;

  @override
  ConsumerState<BankRuleFailuresScreen> createState() => _BankRuleFailuresScreenState();
}

class _BankRuleFailuresScreenState extends ConsumerState<BankRuleFailuresScreen> {
  bool _busy = false;

  /// Quy tắc hiện hành — nạp lại sau khi sửa để dòng nguyên nhân đoán theo quy tắc mới.
  late BankRule _rule = widget.rule;

  Future<void> _useAsSample(SampleKind kind, String text) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => BankRuleFormScreen(rule: _rule, prefill: (kind: kind, text: text))),
    );
    if (saved != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final rules = await ref.read(bankRulesAdminServiceProvider).listAll();
      if (!mounted) return;
      setState(() => _rule = rules.firstWhere((r) => r.id == _rule.id, orElse: () => _rule));
    } catch (_) {
      // Không nạp lại được thì dòng nguyên nhân tạm đoán theo quy tắc cũ — không chặn việc Xử lý lại.
    }
    messenger.showSnackBarNow(const SnackBar(content: Text('Đã lưu quy tắc — bấm Xử lý lại để đọc lại các thông báo')));
  }

  Future<void> _reprocess() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final total = await ref.read(bankRulesAdminServiceProvider).reprocess(widget.rule.id);
      messenger.showSnackBarNow(SnackBar(content: Text('Đã xử lý lại $total sự kiện')));
      ref.invalidate(_failuresProvider(widget.rule.id));
    } catch (e) {
      messenger.showSnackBarNow(SnackBar(content: Text('Không xử lý lại được: ${userMessage(e)}')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Chưa đọc được · ${widget.rule.label}'),
        actions: [
          TextButton(
            onPressed: _busy || ref.watch(connectivityStateProvider) != ConnectivityState.online ? null : _reprocess,
            child: const Text('Xử lý lại'),
          ),
        ],
      ),
      body: ref.watch(_failuresProvider(widget.rule.id)).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Không tải được: ${userMessage(e)}')),
            data: (items) => items.isEmpty
                ? const Center(child: Text('Không còn sự kiện nào chưa đọc được'))
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'Mỗi thông báo có dòng nguyên nhân. Bấm "Dùng làm mẫu" để mở quy tắc với văn bản và regex '
                        'điền sẵn, bấm Thử ngay rồi Lưu — sau đó quay lại bấm Xử lý lại.',
                      ),
                      const SizedBox(height: 12),
                      for (final item in items) _FailureCard(item: item, rule: _rule, onUseAsSample: _useAsSample),
                    ],
                  ),
          ),
    );
  }
}

/// Một thông báo chưa đọc được: nguyên văn, nguyên nhân đoán được, và lối tắt dùng nó làm mẫu.
class _FailureCard extends StatelessWidget {
  const _FailureCard({required this.item, required this.rule, required this.onUseAsSample});

  final BankEventFailureItem item;
  final BankRule rule;
  final void Function(SampleKind kind, String text) onUseAsSample;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final raw = item.rawText;
    final diagnosis = diagnoseFailure(raw, rule);
    final useAs = diagnosis.useAs;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: SelectableText(raw ?? '(nội dung đã bị xoá theo hạn lưu trữ)')),
                if (raw != null)
                  IconButton(
                    tooltip: 'Chép',
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () => Clipboard.setData(ClipboardData(text: raw)),
                  ),
              ],
            ),
            Text(
              '${item.refCode} · ${formatDateTimeForDisplay(item.receivedAt)}',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: scheme.tertiary),
                const SizedBox(width: 6),
                Expanded(child: Text(diagnosis.message)),
              ],
            ),
            if (raw != null && useAs != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => onUseAsSample(useAs, raw),
                  icon: const Icon(Icons.edit_note_rounded),
                  label: Text(useAs == SampleKind.debit ? 'Dùng làm mẫu tiền ra' : 'Dùng làm mẫu tiền vào'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
