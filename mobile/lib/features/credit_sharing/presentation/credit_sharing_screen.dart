import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/widgets/snack_bar_now.dart';
import '../../ekyc/data/identity_service.dart';
import '../../ekyc/presentation/ekyc_screen.dart';
import '../../ekyc/presentation/step_up_dialog.dart';
import '../data/credit_sharing_service.dart';

/// Profile → Chia sẻ hồ sơ (eKYC EK-03): yêu cầu đang chờ, đồng ý đang hiệu lực, lịch sử.
/// Đồng ý phải quét mặt; rút lại thì không (rút phải dễ hơn đồng ý).
class CreditSharingScreen extends ConsumerWidget {
  const CreditSharingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final consents = ref.watch(shareConsentsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Chia sẻ hồ sơ')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(shareConsentsProvider.future),
        child: consents.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => ListView(
            padding: const EdgeInsets.all(24),
            children: [Text('Không tải được: ${userMessage(err)}')],
          ),
          data: (items) {
            final pending = items.where((c) => c.isPending).toList();
            final active = items.where((c) => c.isActive).toList();
            final past = items.where((c) => !c.isPending && !c.isActive).toList();
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Tổ chức tín dụng chỉ xem được hồ sơ uy tín của bạn khi bạn đồng ý bằng khuôn mặt. '
                  'Bạn rút lại được bất cứ lúc nào.',
                  style: TextStyle(fontSize: 13),
                ),
                if (items.isEmpty) ...[
                  const SizedBox(height: 32),
                  const Center(child: Text('Chưa có yêu cầu xem hồ sơ nào.')),
                ],
                for (final (title, list) in [
                  ('Đang chờ bạn quyết định', pending),
                  ('Đang cho xem', active),
                  ('Lịch sử', past),
                ])
                  if (list.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    for (final consent in list) _ConsentCard(consent: consent),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ConsentCard extends ConsumerStatefulWidget {
  const _ConsentCard({required this.consent});

  final ShareConsent consent;

  @override
  ConsumerState<_ConsentCard> createState() => _ConsentCardState();
}

class _ConsentCardState extends ConsumerState<_ConsentCard> {
  bool _busy = false;

  ShareConsent get c => widget.consent;

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(shareConsentsProvider);
      if (mounted) ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(
          SnackBar(content: Text(userMessage(e)), backgroundColor: Theme.of(context).colorScheme.error),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Chưa eKYC thì không ký được: đưa sang màn xác minh trước.
  Future<void> _approve() async {
    final identity = await ref.read(identityStatusProvider.future);
    if (!mounted) return;
    if (!identity.isVerified) {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const EkycScreen()));
      ref.invalidate(identityStatusProvider);
      return;
    }
    final token = await showStepUpDialog(
      context,
      purpose: stepUpPurposeConsentSign,
      subjectId: c.id,
      reason: 'Bạn đang đồng ý cho ${c.lenderName} xem hồ sơ uy tín. Quét khuôn mặt để ký đồng ý.',
    );
    if (token == null) return;
    await _run(
      () => ref.read(creditSharingServiceProvider).approve(c.id, stepUpToken: token),
      'Đã đồng ý cho ${c.lenderName} xem hồ sơ',
    );
  }

  Future<void> _revoke() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rút lại đồng ý?'),
        content: Text('${c.lenderName} sẽ không xem được hồ sơ của bạn nữa kể từ bây giờ.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Rút lại')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(() => ref.read(creditSharingServiceProvider).revoke(c.id), 'Đã rút lại đồng ý');
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final expiresAt = c.expiresAt;
    final lastAccessed = c.lastAccessedAt;
    Widget row(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w600)),
                  TextSpan(text: value),
                ])),
              ),
            ],
          ),
        );

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(c.lenderName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                if (!c.isPending) Chip(label: Text(_statusLabel(c.status)), visualDensity: VisualDensity.compact),
              ],
            ),
            // Thiết kế 5.2: đủ 4 thông tin ai xem, xem gì, để làm gì, đến khi nào trước khi cho đồng ý.
            row(Icons.business_rounded, 'Ai xem', '${c.lenderName} (${c.lenderCode})'),
            row(Icons.description_outlined, 'Xem gì', shareScopeLabel(c.scope)),
            row(Icons.flag_outlined, 'Để làm gì', c.purpose),
            row(
              Icons.event_outlined,
              'Đến khi nào',
              expiresAt == null ? '${c.durationDays} ngày kể từ khi đồng ý' : formatDateTimeForDisplay(expiresAt),
            ),
            if (!c.isPending)
              row(
                Icons.visibility_outlined,
                'Đã xem',
                c.accessCount == 0
                    ? 'chưa lần nào'
                    : '${c.accessCount} lần, gần nhất ${formatDateTimeForDisplay(lastAccessed!)}',
              ),
            const SizedBox(height: 12),
            if (c.isPending)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() => ref.read(creditSharingServiceProvider).decline(c.id), 'Đã từ chối'),
                    child: const Text('Từ chối'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    // Theme đặt nút rộng hết cỡ (Size.fromHeight); trong Row là rộng vô hạn, màn hình trắng.
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                    onPressed: _busy ? null : _approve,
                    icon: const Icon(Icons.face_retouching_natural_rounded),
                    label: const Text('Đồng ý và quét mặt'),
                  ),
                ],
              ),
            if (c.isActive)
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(onPressed: _busy ? null : _revoke, child: const Text('Rút lại đồng ý')),
              ),
          ],
        ),
      ),
    );
  }
}

String _statusLabel(String status) => switch (status) {
      'APPROVED' => 'Đang hiệu lực',
      'DECLINED' => 'Đã từ chối',
      'REVOKED' => 'Đã rút lại',
      'EXPIRED' => 'Hết hạn',
      _ => status,
    };
