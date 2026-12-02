import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../balances/data/balances_service.dart';
import '../../balances/presentation/payment_qr_screen.dart';
import '../../balances/presentation/settlement_error_messages.dart';
import '../../debt_book/data/debt_book_service.dart';
import '../data/friends_service.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Mở màn "Nợ với X" — dùng chung cho tab Bạn bè và tab Sổ nợ.
Future<void> openFriendDebt(BuildContext context, String friendId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FriendDebtScreen(friendId: friendId)));

/// Màn "Nợ với X" (spec 2026-11-19-ban-be-so-no-design.md, Mục 3.1): tổng ròng và từng nguồn (Sổ nợ, nhóm),
/// mỗi nguồn trả riêng bằng luồng thanh toán sẵn có của nhóm đó.
class FriendDebtScreen extends ConsumerStatefulWidget {
  const FriendDebtScreen({required this.friendId, super.key});

  final String friendId;

  @override
  ConsumerState<FriendDebtScreen> createState() => _FriendDebtScreenState();
}

class _FriendDebtScreenState extends ConsumerState<FriendDebtScreen> {
  final _busy = <String>{};
  bool _reminded = false;

  Future<void> _record(String friendId) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final groupId = await ref.read(debtBookServiceProvider).openHiddenGroup([friendId]);
      if (!mounted) return;
      await context.push('${AppRoute.createExpense}?groupId=$groupId');
      if (mounted) refreshDebtViews(ref);
    } catch (e) {
      messenger.showSnackBarNow(SnackBar(content: Text(userMessage(e))));
    }
  }

  Future<void> _remind() async {
    setState(() => _busy.add('remind'));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(friendsServiceProvider).remindDebt(widget.friendId);
      messenger.showSnackBarNow(const SnackBar(content: Text('Đã gửi lời nhắc trả nợ')));
      if (!mounted) return;
      setState(() => _reminded = true);
      ref.invalidate(friendDebtSummariesProvider);
    } catch (e) {
      messenger.showSnackBarNow(SnackBar(content: Text(userMessage(e))));
    } finally {
      if (mounted) setState(() => _busy.remove('remind'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(friendDebtDetailProvider(widget.friendId));
    return Scaffold(
      appBar: AppBar(title: Text(detail.value?.displayName ?? 'Nợ với bạn bè')),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) =>
            AppErrorView(failure: e, onRetry: () => ref.invalidate(friendDebtDetailProvider(widget.friendId))),
        data: (d) => RefreshIndicator(
          onRefresh: () => ref.refresh(friendDebtDetailProvider(widget.friendId).future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _header(d),
              const SizedBox(height: 20),
              if (d.sources.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('Chi tiết theo nguồn', style: Theme.of(context).textTheme.titleSmall),
                ),
              for (final s in d.sources) ...[
                FriendDebtSourceCard(source: s, friendName: d.displayName),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(FriendDebtDetail d) {
    final scheme = Theme.of(context).colorScheme;
    final amount = formatVndForDisplay(BigInt.parse(d.netAmount).abs().toString());
    final (String line, Color color) = switch (d.sign) {
      1 => ('${d.displayName} nợ bạn $amount', scheme.primary),
      -1 => ('Bạn nợ ${d.displayName} $amount', scheme.error),
      _ => ('Đã cân bằng', scheme.onSurfaceVariant),
    };
    final mixed = d.sources.any((s) => s.friendOwesMe) && d.sources.any((s) => !s.friendOwesMe);
    final reminded = _reminded || d.remindedToday;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundImage: d.avatarUrl == null ? null : NetworkImage(d.avatarUrl!),
                  child: d.avatarUrl == null && d.displayName.isNotEmpty
                      ? Text(d.displayName.characters.first.toUpperCase())
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(line, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: color)),
                ),
              ],
            ),
            if (mixed) ...[
              const SizedBox(height: 8),
              Text(
                'Tổng đã bù trừ giữa các nguồn, nhưng mỗi nguồn vẫn trả riêng.',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _record(d.friendId),
                  icon: const Icon(Icons.edit_note_rounded, size: 20),
                  label: const Text('Ghi khoản'),
                ),
                if (d.sign > 0)
                  OutlinedButton.icon(
                    onPressed: reminded || _busy.contains('remind') ? null : _remind,
                    icon: Icon(reminded ? Icons.check_circle_outline : Icons.notifications_active_outlined, size: 20),
                    label: Text(reminded ? 'Đã nhắc hôm nay' : 'Nhắc nợ'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Một nguồn nợ (Chi riêng hoặc một nhóm) kèm đúng nút cho trạng thái của nó — dùng ở màn "Nợ với X" và khi xổ thẻ bạn
/// ở tab Bạn bè. Mỗi thao tác xong thì đồng bộ nhóm đó và làm mới mọi màn số nợ.
class FriendDebtSourceCard extends ConsumerStatefulWidget {
  const FriendDebtSourceCard({required this.source, required this.friendName, super.key});

  final FriendDebtSource source;
  final String friendName;

  @override
  ConsumerState<FriendDebtSourceCard> createState() => _FriendDebtSourceCardState();
}

class _FriendDebtSourceCardState extends ConsumerState<FriendDebtSourceCard> {
  final _busy = <String>{};

  String _errorText(Object e) {
    final inner = e is DioException ? e.error : e;
    if (inner is ApiException) {
      if (inner.errorCode == 'PAYMENT_QR_ACTIVE') return inner.message;
      return settlementErrorMessage(inner.errorCode);
    }
    return userMessage(e);
  }

  /// Chạy một thao tác của một nguồn: khóa nút, xong thì đồng bộ nhóm đó và làm mới mọi màn số nợ.
  Future<void> _run(String key, String groupId, Future<void> Function() action) async {
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));
    final messenger = ScaffoldMessenger.of(context);
    // Đọc trước mọi `await`: thẻ có thể bị gỡ khỏi cây giữa chừng, lúc đó `ref` không còn dùng được.
    final engine = ref.read(groupSyncEngineProvider);
    try {
      await action();
    } catch (e) {
      messenger.showSnackBarNow(SnackBar(content: Text(_errorText(e))));
    } finally {
      await engine.refresh(groupId, force: true);
      if (mounted) {
        refreshDebtViews(ref);
        setState(() => _busy.remove(key));
      }
    }
  }

  Future<void> _openQr(String settlementId, String amount, String payeeName) => Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => PaymentQrScreen(settlementId: settlementId, amount: amount, payeeName: payeeName),
        ),
      );

  Future<void> _pay(FriendDebtSource s, String friendName) => _run('pay:${s.groupId}', s.groupId, () async {
        final open = s.openSettlement;
        if (open != null && open.payerIsMe && !open.awaitingConfirmation) {
          await _openQr(open.id, open.amount, friendName);
          return;
        }
        final detail = await ref
            .read(balancesServiceProvider)
            .createSelfPay(s.groupId, toMemberId: s.friendMemberId, amount: s.absAmount);
        if (mounted) await _openQr(detail.id, detail.amount, friendName);
      });

  Future<void> _markPaid(FriendDebtSource s) => _run('paid:${s.groupId}', s.groupId, () {
        final open = s.openSettlement;
        final service = ref.read(balancesServiceProvider);
        return open != null && open.payerIsMe
            ? service.markPaid(open.id)
            : service.createManual(s.groupId, toMemberId: s.friendMemberId, amount: s.absAmount);
      });

  @override
  Widget build(BuildContext context) {
    final s = widget.source;
    final friendName = widget.friendName;
    final scheme = Theme.of(context).colorScheme;
    final amount = formatVndForDisplay(s.absAmount);
    final open = s.openSettlement;
    final busy = _busy.contains('pay:${s.groupId}') || _busy.contains('paid:${s.groupId}');

    final String caption;
    List<Widget> actions = const [];
    if (!s.friendOwesMe) {
      if (open != null && open.awaitingConfirmation) {
        caption = 'Đã báo chuyển, đang chờ $friendName xác nhận';
      } else {
        final resumable = open != null && open.payerIsMe;
        caption = resumable ? 'Bạn đã mở mã QR nhưng chưa báo đã chuyển' : 'Bạn cần chuyển khoản này';
        actions = [
          FilledButton(
            onPressed: busy ? null : () => _pay(s, friendName),
            child: Text(resumable ? 'Tiếp tục thanh toán' : 'Thanh toán'),
          ),
          OutlinedButton(onPressed: busy ? null : () => _markPaid(s), child: const Text('Tôi đã chuyển')),
        ];
      }
    } else if (open != null && open.awaitingConfirmation && !open.payerIsMe) {
      caption = '$friendName báo đã chuyển ${formatVndForDisplay(open.amount)}';
      actions = [
        FilledButton(
          onPressed: busy
              ? null
              : () => _run('paid:${s.groupId}', s.groupId, () => ref.read(balancesServiceProvider).confirm(open.id)),
          child: const Text('Đã nhận'),
        ),
        OutlinedButton(
          onPressed: busy
              ? null
              : () => _run('paid:${s.groupId}', s.groupId, () => ref.read(balancesServiceProvider).decline(open.id)),
          child: const Text('Chưa nhận'),
        ),
      ];
    } else {
      caption = 'Đang chờ $friendName chuyển';
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(s.hidden ? Icons.menu_book_rounded : Icons.groups_rounded,
                    size: 20, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(s.label,
                      overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                Text(
                  s.friendOwesMe ? '+$amount' : '-$amount',
                  style: TextStyle(fontWeight: FontWeight.w700, color: s.friendOwesMe ? scheme.primary : scheme.error),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(caption, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 10),
              // Theme đặt nút Filled rộng hết hàng — chia đôi hàng cho hai nút.
              Row(
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: actions[i]),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
