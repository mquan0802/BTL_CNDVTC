import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/card_back_button.dart';
import '../../groups/data/groups_service.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../data/balances_service.dart';
import '../domain/my_member.dart';
import '../domain/settlement_detail.dart';
import 'payment_qr_screen.dart';
import 'settlement_error_messages.dart';
import 'settlement_providers.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Màn chi tiết một thanh toán — nơi duy nhất thực hiện thao tác lên nó.
/// Danh sách (`SettlementPlanScreen`) chỉ tóm tắt; mọi nút bấm sống ở đây để
/// tránh hai nơi giữ cùng một logic chuyển trạng thái.
class SettlementDetailScreen extends ConsumerWidget {
  const SettlementDetailScreen({required this.group, required this.settlementId, super.key});

  final GroupDetail group;
  final String settlementId;

  String _name(String memberId) {
    for (final m in group.members) {
      if (m.id == memberId) return m.displayName;
    }
    return 'Thành viên';
  }

  String? _statusLabel(String status) => switch (status) {
        'PENDING' => 'Đang chờ người trả',
        'AWAITING_CONFIRMATION' => 'Đã báo chuyển · chờ xác nhận',
        'COMPLETED' => 'Hoàn tất',
        'REJECTED' => 'Đã từ chối',
        'CANCELLED' => 'Đã hủy',
        _ => status,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(settlementDetailProvider(settlementId));
    final scheme = Theme.of(context).colorScheme;

    final page = pageColor(scheme);
    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: page,
      appBar: AppBar(
        backgroundColor: page,
        centerTitle: true,
        leading: canPop ? const CardBackButton() : null,
        leadingWidth: 56,
        title: const Text('Chi tiết thanh toán', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      ),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Không tải được: ${userMessage(err)}')),
        data: (detail) => _DetailBody(
          group: group,
          detail: detail,
          nameOf: _name,
          statusLabel: _statusLabel(detail.status) ?? detail.status,
          scheme: scheme,
        ),
      ),
    );
  }
}

class _DetailBody extends ConsumerStatefulWidget {
  const _DetailBody({
    required this.group,
    required this.detail,
    required this.nameOf,
    required this.statusLabel,
    required this.scheme,
  });

  final GroupDetail group;
  final SettlementDetail detail;
  final String Function(String memberId) nameOf;
  final String statusLabel;
  final ColorScheme scheme;

  @override
  ConsumerState<_DetailBody> createState() => _DetailBodyState();
}

class _DetailBodyState extends ConsumerState<_DetailBody> {
  bool _busy = false;

  String? _errorCodeText(Object e) {
    final inner = e is DioException ? e.error : e;
    return inner is ApiException ? inner.errorCode : null;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      _afterChange();
    } catch (e) {
      messenger.showSnackBarNow(SnackBar(content: Text(settlementErrorMessage(_errorCodeText(e)))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPaymentQr() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PaymentQrScreen(
          settlementId: widget.detail.id,
          amount: widget.detail.amount,
          payeeName: widget.nameOf(widget.detail.payeeMemberId),
        ),
      ),
    );
    if (changed == true) _afterChange();
  }

  /// Sau khi đổi trạng thái thanh toán: tải lại chính màn này VÀ kéo lại dữ liệu nhóm — danh sách thanh toán,
  /// số dư, banner chờ xác nhận ở màn nhóm/kế hoạch đọc từ kho trên máy, không kéo thì phải thoát ra vào lại mới thấy.
  void _afterChange() {
    ref.invalidate(settlementDetailProvider(widget.detail.id));
    ref.read(groupSyncEngineProvider).refresh(widget.group.id, force: true);
    ref.invalidate(suggestionsProvider(widget.group.id));
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final scheme = widget.scheme;
    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    final myMemberId = myMemberIdOf(widget.group, myUserId);
    final service = ref.read(balancesServiceProvider);
    final warnings = ref.watch(settlementBankWarningsProvider(detail.id)).value ?? 0;

    final members = widget.group.members;
    // Màu avatar theo vị trí thành viên trong nhóm — trùng màu với avatar người đó ở tab Số dư.
    (Color, Color) colorsOf(String memberId) => avatarColors(members.indexWhere((m) => m.id == memberId).clamp(0, 99));
    final infoRows = [
      if (detail.actualAmount != null && detail.actualAmount != detail.amount)
        _InfoRow(
            icon: Icons.account_balance_wallet_outlined,
            label: 'Thực nhận',
            value: formatVndForDisplay(detail.actualAmount!)),
      _InfoRow(
        icon: Icons.credit_card_rounded,
        label: 'Phương thức',
        value: detail.paymentMethod == 'GATEWAY' ? 'VietQR' : 'Thủ công',
      ),
      _InfoRow(icon: Icons.schedule_rounded, label: 'Tạo lúc', value: formatDateTimeForDisplay(detail.createdAt)),
      if (detail.confirmedAt != null)
        _InfoRow(
          icon: Icons.check_circle_outline_rounded,
          label: 'Hoàn tất lúc',
          value: formatDateTimeForDisplay(detail.confirmedAt!),
        ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Thẻ chính: trạng thái, số tiền, ai chuyển → ai nhận.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            decoration: cardDecoration(scheme, radius: 20),
            child: Column(
              children: [
                _StatusPill(status: detail.status, label: widget.statusLabel),
                const SizedBox(height: 12),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    formatVndForDisplay(detail.amount),
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: scheme.onSurface),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.5)),
                ),
                Row(
                  children: [
                    Expanded(
                      child: _Party(
                        role: 'NGƯỜI CHUYỂN',
                        name: widget.nameOf(detail.payerMemberId),
                        colors: colorsOf(detail.payerMemberId),
                      ),
                    ),
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(color: pageColor(scheme), shape: BoxShape.circle),
                      child: Icon(Icons.arrow_forward_rounded, size: 18, color: scheme.onSurfaceVariant),
                    ),
                    Expanded(
                      child: _Party(
                        role: 'NGƯỜI NHẬN',
                        name: widget.nameOf(detail.payeeMemberId),
                        colors: colorsOf(detail.payeeMemberId),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Thẻ thông tin: mỗi dòng một ô icon nhạt + nhãn + giá trị, kẻ ngăn giữa các dòng.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: cardDecoration(scheme, radius: 20),
            child: Column(
              children: [
                for (var i = 0; i < infoRows.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.5)),
                  infoRows[i],
                ],
              ],
            ),
          ),
          if (warnings > 0) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(12)),
              child: Text(
                'Có $warnings giao dịch ngân hàng mang mã của thanh toán này về sau khi nó đã kết thúc. '
                'Hệ thống không tự đổi trạng thái — hai bên kiểm tra lại, chuyển thừa thì hoàn cho nhau rồi '
                'ghi bằng "Tôi đã thanh toán ngoài hệ thống".',
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
          const SizedBox(height: 20),
          ..._actions(detail, myMemberId, service),
        ],
      ),
    );
  }

  List<Widget> _actions(SettlementDetail detail, String? myMemberId, BalancesService service) {
    final isPayer = detail.payerMemberId == myMemberId;
    final isPayee = detail.payeeMemberId == myMemberId;

    if (detail.status == 'PENDING' && isPayer) {
      return [
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            onPressed: _busy ? null : _openPaymentQr,
            icon: const Icon(Icons.qr_code_rounded, size: 18),
            label: const Text('Thanh toán trong hệ thống'),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy ? null : () => _run(() => service.markPaid(detail.id)),
                child: const Text('Tôi đã chuyển'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: _busy ? null : () => _run(() => service.decline(detail.id)),
                child: const Text('Từ chối'),
              ),
            ),
          ],
        ),
      ];
    }

    if (detail.status == 'PENDING' && isPayee) {
      return [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: _busy ? null : () => _run(() => service.cancel(detail.id)),
            child: const Text('Hủy yêu cầu'),
          ),
        ),
      ];
    }

    if (detail.status == 'AWAITING_CONFIRMATION' && isPayee) {
      return [
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            onPressed: _busy ? null : () => _run(() => service.confirm(detail.id)),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            child: const Text('Xác nhận đã nhận'),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: _busy ? null : () => _run(() => service.decline(detail.id)),
            child: const Text('Từ chối'),
          ),
        ),
      ];
    }

    if (detail.status == 'AWAITING_CONFIRMATION' && isPayer) {
      return [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: _busy ? null : () => _run(() => service.cancel(detail.id)),
            child: const Text('Hủy'),
          ),
        ),
      ];
    }

    return const [];
  }
}

/// Nhãn trạng thái dạng viên thuốc: hoàn tất màu chủ đạo, đang chờ màu hổ phách, từ chối/hủy màu lỗi.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status, required this.label});

  final String status;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, fg, bg) = switch (status) {
      'COMPLETED' => (Icons.check_circle_rounded, scheme.primary, tintColor(scheme)),
      'REJECTED' || 'CANCELLED' => (Icons.cancel_rounded, scheme.error, scheme.error.withValues(alpha: 0.1)),
      _ => (Icons.schedule_rounded, avatarColors(1).$2, avatarColors(1).$1),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg))),
        ],
      ),
    );
  }
}

/// Một bên của thanh toán: avatar chữ cái đầu, vai trò (chữ hoa nhỏ), tên.
class _Party extends StatelessWidget {
  const _Party({required this.role, required this.name, required this.colors});

  final String role;
  final String name;
  final (Color, Color) colors;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        CircleAvatar(
          radius: 22,
          backgroundColor: colors.$1,
          foregroundColor: colors.$2,
          child: Text(
            name.isEmpty ? '?' : name[0].toUpperCase(),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          role,
          style: TextStyle(fontSize: 11, letterSpacing: 0.4, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: pageColor(scheme), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 18, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
