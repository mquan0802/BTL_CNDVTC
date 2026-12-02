import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../data/recurring_service.dart';
import '../domain/recurring_models.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Banner "Tiền điện đang chờ bạn nhập số tiền" trong chi tiết nhóm (spec B7). Luôn hiện khi còn kỳ chờ —
/// bù cho việc push chỉ gửi một lần mỗi kỳ (Đ-7). Lỗi tải thì im lặng: banner phụ, không chặn màn nhóm.
class RecurringPendingBanner extends ConsumerWidget {
  const RecurringPendingBanner({required this.groupId, super.key});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(pendingRecurringRunsProvider).value ?? const <PendingRecurringRun>[];
    final mine = pendingOfGroup(all, groupId);
    if (mine.isEmpty) return const SizedBox.shrink();

    final text = mine.length == 1
        ? '${mine.first.title} đang chờ bạn nhập số tiền'
        : '${mine.length} khoản định kỳ đang chờ bạn nhập số tiền';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: Theme.of(context).colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () =>
              mine.length == 1 ? resolvePendingRecurringRun(context, ref, mine.first) : _pick(context, ref, mine),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                const Icon(Icons.event_repeat_rounded),
                const SizedBox(width: 12),
                Expanded(child: Text(text)),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pick(BuildContext context, WidgetRef ref, List<PendingRecurringRun> runs) async {
    final run = await showModalBottomSheet<PendingRecurringRun>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final r in runs)
              ListTile(
                leading: const Icon(Icons.receipt_long_rounded),
                title: Text(r.title),
                subtitle: Text('Kỳ ${formatDateForDisplay(r.scheduledFor.toLocal())}'),
                onTap: () => Navigator.of(ctx).pop(r),
              ),
          ],
        ),
      ),
    );
    if (run != null && context.mounted) await resolvePendingRecurringRun(context, ref, run);
  }
}

/// Hộp nhập số tiền thực tế cho một kỳ định kỳ đang chờ — dùng chung cho banner và khi mở từ thông báo.
Future<void> resolvePendingRecurringRun(BuildContext context, WidgetRef ref, PendingRecurringRun run) async {
  final amount = TextEditingController(text: run.amount ?? '');
  final action = await showDialog<_Action>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(run.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Kỳ ${formatDateForDisplay(run.scheduledFor.toLocal())}. Nhập số tiền thực tế để tạo khoản chi.'),
          const SizedBox(height: 12),
          TextField(
            controller: amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Số tiền thực tế', suffixText: 'đ'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(_Action.skip), child: const Text('Bỏ qua kỳ này')),
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Để sau')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(_Action.confirm), child: const Text('Xác nhận')),
      ],
    ),
  );
  final value = amount.text.trim();
  amount.dispose();
  if (action == null || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  if (action == _Action.confirm && (value.isEmpty || BigInt.parse(value) == BigInt.zero)) {
    messenger.showSnackBarNow(const SnackBar(content: Text('Số tiền phải lớn hơn 0')));
    return;
  }
  try {
    final service = ref.read(recurringServiceProvider);
    final engine = ref.read(groupSyncEngineProvider);
    if (action == _Action.confirm) {
      await service.confirmRun(run.id, value);
      engine.refresh(run.groupId);
    } else {
      await service.skipRun(run.id);
    }
    // Banner biến mất giữa chừng thì `ref` hết dùng được — vẫn báo thành công.
    if (context.mounted) ref.invalidate(pendingRecurringRunsProvider);
    messenger.showSnackBarNow(
      SnackBar(content: Text(action == _Action.confirm ? 'Đã tạo khoản chi ${run.title}' : 'Đã bỏ qua kỳ này')),
    );
  } on Object catch (e) {
    messenger.showSnackBarNow(SnackBar(content: Text(userMessage(e))));
  }
}

enum _Action { confirm, skip }
