import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/formatters.dart';
import '../data/bank_rules_admin_service.dart';

final _failuresProvider = FutureProvider.autoDispose.family<List<BankEventFailureItem>, String>(
  (ref, ruleId) => ref.watch(bankRulesAdminServiceProvider).failures(ruleId),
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

  Future<void> _reprocess() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final total = await ref.read(bankRulesAdminServiceProvider).reprocess(widget.rule.id);
      messenger.showSnackBar(SnackBar(content: Text('Đã xử lý lại $total sự kiện')));
      ref.invalidate(_failuresProvider(widget.rule.id));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Không xử lý lại được: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Chưa đọc được · ${widget.rule.label}'),
        actions: [TextButton(onPressed: _busy ? null : _reprocess, child: const Text('Xử lý lại'))],
      ),
      body: ref.watch(_failuresProvider(widget.rule.id)).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Không tải được: $e')),
            data: (items) => items.isEmpty
                ? const Center(child: Text('Không còn sự kiện nào chưa đọc được'))
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'Chép nguyên văn một thông báo dưới đây vào ô văn bản mẫu, sửa quy tắc, bấm Thử ngay rồi '
                        'Lưu — sau đó quay lại bấm Xử lý lại.',
                      ),
                      const SizedBox(height: 12),
                      for (final item in items)
                        Card(
                          child: ListTile(
                            title: SelectableText(item.rawText ?? '(nội dung đã bị xoá theo hạn lưu trữ)'),
                            subtitle: Text('${item.refCode} · ${formatDateTimeForDisplay(item.receivedAt)}'),
                            trailing: item.rawText == null
                                ? null
                                : IconButton(
                                    tooltip: 'Chép',
                                    icon: const Icon(Icons.copy_rounded),
                                    onPressed: () => Clipboard.setData(ClipboardData(text: item.rawText!)),
                                  ),
                          ),
                        ),
                    ],
                  ),
          ),
    );
  }
}
