import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../groups/data/groups_service.dart';
import '../data/recurring_service.dart';
import '../domain/recurring_models.dart';
import 'recurring_rule_form_screen.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Màn "Lịch định kỳ" của nhóm (spec B7): mọi thành viên xem, chỉ chủ nhóm thêm/sửa/tạm dừng/ngừng.
class RecurringRulesScreen extends ConsumerWidget {
  const RecurringRulesScreen({required this.group, super.key});

  final GroupDetail group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(recurringRulesProvider(group.id));

    return Scaffold(
      appBar: AppBar(title: const Text('Lịch định kỳ')),
      floatingActionButton: group.isOwner
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Thêm lịch'),
            )
          : null,
      body: rules.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(userMessage(error)),
              TextButton(onPressed: () => ref.invalidate(recurringRulesProvider(group.id)), child: const Text('Thử lại')),
            ],
          ),
        ),
        data: (items) => items.isEmpty
            ? const EmptyStateView(
                message: 'Chưa có lịch định kỳ nào.\nVí dụ: tiền nhà mùng 1, nhắc nợ mùng 5.',
                icon: Icons.event_repeat_rounded,
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(recurringRulesProvider(group.id).future),
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    for (final rule in items)
                      _RuleTile(
                        rule: rule,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => RecurringRuleDetailScreen(group: group, rule: rule),
                        )),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _openForm(BuildContext context, WidgetRef ref) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => RecurringRuleFormScreen(group: group),
    ));
    if (saved == true) ref.invalidate(recurringRulesProvider(group.id));
  }
}

/// "Hằng tháng · Kỳ tới 01/12/2026 08:00 · 4.000.000 đ"
String ruleSummary(RecurringRule rule) {
  final parts = [cadenceLabel(rule.cadence), 'Kỳ tới ${formatDateTimeForDisplay(rule.nextRunAt.toLocal())}'];
  if (!rule.isDebtReminder) {
    parts.add(rule.requiresConfirmation ? 'Nhập số tiền khi đến hạn' : formatVndForDisplay(rule.amount ?? '0'));
  }
  return parts.join(' · ');
}

class _RuleTile extends StatelessWidget {
  const _RuleTile({required this.rule, required this.onTap});

  final RecurringRule rule;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(rule.isDebtReminder ? Icons.alarm_rounded : Icons.receipt_long_rounded),
      title: Text(rule.title),
      subtitle: Text(
        rule.isPaused ? 'Tạm dừng${rule.pauseReason != null ? ': ${rule.pauseReason}' : ''}' : ruleSummary(rule),
        style: rule.isPaused ? TextStyle(color: scheme.error) : null,
      ),
      trailing: rule.isPaused ? const Chip(label: Text('Tạm dừng')) : const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}

/// Chi tiết một lịch: cấu hình, lịch sử kỳ, và thao tác của chủ nhóm.
class RecurringRuleDetailScreen extends ConsumerStatefulWidget {
  const RecurringRuleDetailScreen({required this.group, required this.rule, super.key});

  final GroupDetail group;
  final RecurringRule rule;

  @override
  ConsumerState<RecurringRuleDetailScreen> createState() => _RecurringRuleDetailScreenState();
}

class _RecurringRuleDetailScreenState extends ConsumerState<RecurringRuleDetailScreen> {
  late RecurringRule _rule = widget.rule;
  bool _busy = false;

  String _memberName(String? memberId) {
    for (final m in widget.group.members) {
      if (m.id == memberId) return m.displayName;
    }
    return 'Thành viên đã rời nhóm';
  }

  Future<void> _run(Future<void> Function() action, {String? done, bool popAfter = false}) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ref.invalidate(recurringRulesProvider(widget.group.id));
      if (done != null) ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(done)));
      if (popAfter) Navigator.of(context).pop();
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(userMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reload() async {
    final rules = await ref.refresh(recurringRulesProvider(widget.group.id).future);
    for (final r in rules) {
      if (r.id == _rule.id && mounted) setState(() => _rule = r);
    }
  }

  Future<void> _togglePause() => _run(() async {
        final service = ref.read(recurringServiceProvider);
        if (_rule.isPaused) {
          await service.resumeRule(_rule.id);
        } else {
          await service.pauseRule(_rule.id);
        }
        await _reload();
      }, done: _rule.isPaused ? 'Đã chạy lại lịch' : 'Đã tạm dừng lịch');

  Future<void> _stop() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ngừng hẳn lịch này?'),
        content: const Text('Lịch sẽ không chạy nữa. Các kỳ đang chờ nhập số tiền cũng bị bỏ qua.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Ngừng hẳn')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() => ref.read(recurringServiceProvider).deleteRule(_rule.id), done: 'Đã ngừng lịch', popAfter: true);
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => RecurringRuleFormScreen(group: widget.group, rule: _rule),
    ));
    if (saved == true) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final rule = _rule;
    final runs = ref.watch(recurringRunsProvider(rule.id));
    final isOwner = widget.group.isOwner;

    return Scaffold(
      appBar: AppBar(
        title: Text(rule.title),
        actions: [
          if (isOwner) IconButton(tooltip: 'Sửa', onPressed: _busy ? null : _edit, icon: const Icon(Icons.edit_rounded)),
        ],
      ),
      body: ListView(
        children: [
          if (rule.isPaused)
            Container(
              color: Theme.of(context).colorScheme.errorContainer,
              padding: const EdgeInsets.all(16),
              child: Text(rule.pauseReason == null
                  ? 'Lịch đang tạm dừng.'
                  : 'Hệ thống đã tạm dừng lịch: ${rule.pauseReason}. Hãy sửa lịch rồi chạy lại.'),
            ),
          ListTile(
            leading: Icon(rule.isDebtReminder ? Icons.alarm_rounded : Icons.receipt_long_rounded),
            title: Text(rule.isDebtReminder ? 'Nhắc nợ' : 'Khoản chi định kỳ'),
            subtitle: Text(ruleSummary(rule)),
          ),
          if (!rule.isDebtReminder)
            ListTile(
              leading: const Icon(Icons.person_rounded),
              title: const Text('Người phụ trách'),
              subtitle: Text(_memberName(rule.paidByMemberId)),
            ),
          ListTile(
            leading: const Icon(Icons.event_busy_rounded),
            title: const Text('Ngày kết thúc'),
            subtitle: Text(rule.endsOn == null ? 'Không kết thúc' : formatDateForDisplay(DateTime.parse(rule.endsOn!))),
          ),
          if (isOwner)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _togglePause,
                      icon: Icon(rule.isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                      label: Text(rule.isPaused ? 'Chạy lại' : 'Tạm dừng'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _stop,
                      icon: const Icon(Icons.stop_circle_outlined),
                      label: const Text('Ngừng hẳn'),
                    ),
                  ),
                ],
              ),
            ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text('Lịch sử các kỳ', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          ...runs.when(
            loading: () => const [Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator())],
            error: (error, _) => [ListTile(title: Text(userMessage(error)))],
            data: (items) => items.isEmpty
                ? const [ListTile(title: Text('Chưa chạy kỳ nào'))]
                : [
                    for (final run in items)
                      ListTile(
                        dense: true,
                        title: Text(formatDateTimeForDisplay(run.scheduledFor.toLocal())),
                        trailing: Text(runStatusLabels[run.status] ?? run.status),
                      ),
                  ],
          ),
        ],
      ),
    );
  }
}
