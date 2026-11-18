import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/tab_header.dart';
import '../data/debt_book_service.dart';
import 'pick_friends_sheet.dart';

/// Tab "Sổ nợ" (spec 2026-11-18-nhom-an-no-ca-nhan-design.md, Mục 6): nợ ngoài nhóm theo từng người bạn.
class DebtBookScreen extends ConsumerWidget {
  const DebtBookScreen({super.key});

  Future<void> _record(BuildContext context, WidgetRef ref) async {
    final friendIds = await showPickFriendsSheet(context);
    if (friendIds == null || friendIds.isEmpty || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final groupId = await ref.read(debtBookServiceProvider).openHiddenGroup(friendIds);
      if (!context.mounted) return;
      await context.push('${AppRoute.createExpense}?groupId=$groupId');
      ref.invalidate(friendDebtsProvider);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(userMessage(error))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final debts = ref.watch(friendDebtsProvider);

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _record(context, ref),
        icon: const Icon(Icons.edit_note_rounded),
        label: const Text('Ghi khoản'),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TabHeader.text('Sổ nợ'),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => ref.refresh(friendDebtsProvider.future),
                child: debts.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (error, _) => AppErrorView(failure: error, onRetry: () => ref.invalidate(friendDebtsProvider)),
                  data: (list) => list.isEmpty
                      ? ListView(children: const [_EmptyHint()])
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                          itemCount: list.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) => _FriendDebtCard(debt: list[i]),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(32, 64, 32, 0),
        child: Text(
          'Chưa ghi khoản nào ngoài nhóm.\nBấm "Ghi khoản" để ghi cho mượn hoặc chia tiền với bạn bè.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
}

class _FriendDebtCard extends StatelessWidget {
  const _FriendDebtCard({required this.debt});

  final FriendDebt debt;

  Future<void> _openGroups(BuildContext context) async {
    final groupId = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final g in debt.groups)
              ListTile(
                leading: Icon(g.memberCount == 2 ? Icons.person_rounded : Icons.people_rounded),
                title: Text(g.name, overflow: TextOverflow.ellipsis),
                subtitle: Text('${g.memberCount} người'),
                onTap: () => Navigator.of(sheetContext).pop(g.id),
              ),
          ],
        ),
      ),
    );
    if (groupId != null && context.mounted) await context.push('${AppRoute.debtBook}/$groupId');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final amount = formatVndForDisplay(BigInt.parse(debt.netAmount).abs().toString());
    final (String line, Color color) = switch (debt.sign) {
      1 => ('${debt.displayName} nợ bạn $amount', colorScheme.primary),
      -1 => ('Bạn nợ ${debt.displayName} $amount', colorScheme.error),
      _ => ('Đã cân bằng', colorScheme.onSurfaceVariant),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        onTap: () => _openGroups(context),
        title: Text(debt.displayName, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(line, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
        trailing: Text('${debt.groups.length} sổ', style: TextStyle(color: colorScheme.onSurfaceVariant)),
      ),
    );
  }
}
