import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../share_channels/presentation/share_link_bottom_sheet.dart';
import '../data/group_invites_service.dart';
import '../../../core/widgets/snack_bar_now.dart';

Future<void> showInviteManagementSheet(BuildContext context, {required String groupId, required bool isOwner}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _InviteManagementSheet(groupId: groupId, isOwner: isOwner),
  );
}

final _inviteLinkProvider = FutureProvider.autoDispose.family<InviteLink, String>(
  (ref, groupId) {
    ref.refetchOnReconnect();
    return ref.watch(groupInvitesServiceProvider).getInviteLink(groupId);
  },
);

final _qrInvitesProvider = FutureProvider.autoDispose.family<List<QrInvite>, String>(
  (ref, groupId) {
    ref.refetchOnReconnect();
    return ref.watch(groupInvitesServiceProvider).listQrInvites(groupId);
  },
);

class _InviteManagementSheet extends ConsumerWidget {
  const _InviteManagementSheet({required this.groupId, required this.isOwner});

  final String groupId;
  final bool isOwner;

  Future<DateTime?> _pickExpiry(BuildContext context, {required bool required}) async {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 7)),
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 30)),
      helpText: required ? 'Chọn hạn dùng mã QR (tối đa 30 ngày)' : 'Chọn hạn dùng — bỏ qua để dùng vĩnh viễn',
    );
  }

  Future<void> _rotateLink(BuildContext context, WidgetRef ref) async {
    final expiresAt = await _pickExpiry(context, required: false);
    if (!context.mounted) return;
    try {
      await ref.read(groupInvitesServiceProvider).rotateInviteLink(groupId, expiresAt: expiresAt);
      if (context.mounted) ref.invalidate(_inviteLinkProvider(groupId));
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _createQr(BuildContext context, WidgetRef ref) async {
    final expiresAt = await _pickExpiry(context, required: true);
    if (expiresAt == null || !context.mounted) return;
    try {
      await ref.read(groupInvitesServiceProvider).createQrInvite(groupId, expiresAt);
      if (context.mounted) ref.invalidate(_qrInvitesProvider(groupId));
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _revokeQr(BuildContext context, WidgetRef ref, String inviteId) async {
    try {
      await ref.read(groupInvitesServiceProvider).revokeQrInvite(groupId, inviteId);
      if (context.mounted) ref.invalidate(_qrInvitesProvider(groupId));
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final linkAsync = ref.watch(_inviteLinkProvider(groupId));
    final qrAsync = ref.watch(_qrInvitesProvider(groupId));

    return SafeArea(
      child: DraggableScrollableSheet(
        initialChildSize: 0.75,
        maxChildSize: 0.92,
        minChildSize: 0.4,
        expand: false,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            Text('Link nhóm', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Text('Deep link', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            linkAsync.when(
              loading: () => const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())),
              error: (err, _) => _InlineError(
                message: AppFailure.fromDio(err).message ?? 'Không tải được link',
                onRetry: () => ref.invalidate(_inviteLinkProvider(groupId)),
              ),
              data: (link) => _InviteLinkCard(
                link: link,
                onRotate: isOwner ? () => _rotateLink(context, ref) : null,
              ),
            ),
            if (isOwner) ...[
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Mã QR', style: Theme.of(context).textTheme.labelLarge),
                  TextButton.icon(
                    onPressed: () => _createQr(context, ref),
                    icon: const Icon(Icons.add),
                    label: const Text('Tạo mã mới'),
                  ),
                ],
              ),
              qrAsync.when(
                loading: () => const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())),
                error: (err, _) => _InlineError(
                  message: AppFailure.fromDio(err).message ?? 'Không tải được danh sách mã QR',
                  onRetry: () => ref.invalidate(_qrInvitesProvider(groupId)),
                ),
                data: (invites) => invites.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text('Chưa có mã QR nào'),
                      )
                    : Column(
                        children: [
                          for (final invite in invites)
                            _QrInviteTile(
                              invite: invite,
                              onRevoke: invite.status == 'ACTIVE' ? () => _revokeQr(context, ref, invite.id) : null,
                            ),
                        ],
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InviteLinkCard extends StatelessWidget {
  const _InviteLinkCard({required this.link, required this.onRotate});

  final InviteLink link;
  final VoidCallback? onRotate;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final expiresAt = link.expiresAt;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            link.deepLink,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Text(
            expiresAt == null ? 'Vĩnh viễn' : 'Hết hạn ${formatDateTimeForDisplay(expiresAt)}',
            style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: link.deepLink));
                    ScaffoldMessenger.of(context).showSnackBarNow(const SnackBar(content: Text('Đã sao chép')));
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Sao chép'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => showShareLinkBottomSheet(context, link: link.deepLink),
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('Chia sẻ'),
                ),
              ),
            ],
          ),
          if (onRotate != null)
            TextButton(onPressed: onRotate, child: const Text('Tạo lại link (link cũ mất hiệu lực)')),
        ],
      ),
    );
  }
}

class _QrInviteTile extends StatelessWidget {
  const _QrInviteTile({required this.invite, required this.onRevoke});

  final QrInvite invite;
  final VoidCallback? onRevoke;

  Color _statusColor(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    switch (invite.status) {
      case 'ACTIVE':
        return colorScheme.primary;
      case 'EXPIRED':
        return colorScheme.onSurfaceVariant;
      default:
        return colorScheme.error;
    }
  }

  void _showLargeQr(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        // Nền trắng cố định: QR trên nền tối (giao diện tối) nhiều máy quét không đọc được.
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Rộng hết dialog (co theo màn), không đặt cỡ cứng — máy hẹp sẽ tràn.
              AspectRatio(
                aspectRatio: 1,
                child: QrImageView(key: const ValueKey('qr-large'), data: invite.qrPayload),
              ),
              const SizedBox(height: 12),
              Text(
                'Hết hạn ${formatDateTimeForDisplay(invite.expiresAt)}',
                style: const TextStyle(color: Colors.black87),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _statusLabel => switch (invite.status) {
        'ACTIVE' => 'Đang dùng',
        'EXPIRED' => 'Hết hạn',
        _ => 'Đã thu hồi',
      };

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        leading: QrImageView(data: invite.qrPayload, size: 48),
        // Mã 48px không quét được từ máy khác — bấm vào để phóng to.
        onTap: () => _showLargeQr(context),
        title: Row(
          children: [
            Text(_statusLabel, style: TextStyle(color: _statusColor(context), fontWeight: FontWeight.w600)),
          ],
        ),
        subtitle: Text('Hết hạn ${formatDateTimeForDisplay(invite.expiresAt)}'),
        trailing: onRevoke == null
            ? null
            : TextButton(onPressed: onRevoke, child: const Text('Thu hồi')),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          Expanded(child: Text(message)),
          TextButton(onPressed: onRetry, child: const Text('Thử lại')),
        ],
      ),
    );
  }
}
