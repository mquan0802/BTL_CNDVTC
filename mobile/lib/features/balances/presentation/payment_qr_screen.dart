import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/format/formatters.dart';
import '../../../core/network/api_exception.dart';
import '../data/balances_service.dart';
import '../domain/settlement_detail.dart';
import 'settlement_error_messages.dart';
import 'settlement_providers.dart';

/// Màn QR của luồng "Thanh toán trong hệ thống" (spec Mục 1, Mục 4.7).
///
/// Sinh mã VietQR thật ngay khi mở màn — quét được bằng app ngân hàng, tiền là
/// tiền thật. Chưa có bộ lắng nghe thông báo ngân hàng tự động đối soát (gói
/// riêng, chưa xây), nên sau khi chuyển, người trả vẫn bấm "Tôi đã chuyển" để
/// đi đúng luồng xác nhận thủ công đã có sẵn — không giả, chỉ là chưa có tai
/// nghe tự động phía dưới.
class PaymentQrScreen extends ConsumerStatefulWidget {
  const PaymentQrScreen({required this.settlementId, required this.amount, required this.payeeName, super.key});

  final String settlementId;
  final String amount;
  final String payeeName;

  @override
  ConsumerState<PaymentQrScreen> createState() => _PaymentQrScreenState();
}

class _PaymentQrScreenState extends ConsumerState<PaymentQrScreen> {
  late Future<void> _creating;
  bool _markingPaid = false;
  bool _refreshing = false;

  PaymentIntent? _intent;
  Timer? _countdownTimer;
  Duration? _remaining;

  @override
  void initState() {
    super.initState();
    _creating = _loadIntent(ref.read(balancesServiceProvider).createPaymentIntent(widget.settlementId));
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadIntent(Future<PaymentIntent> request) async {
    final intent = await request;
    if (!mounted) return;
    setState(() => _intent = intent);
    _startCountdown(intent.expiresAt);
  }

  void _startCountdown(DateTime? expiresAt) {
    _countdownTimer?.cancel();
    if (expiresAt == null) return;
    void tick() {
      if (!mounted) return;
      final left = expiresAt.difference(DateTime.now());
      setState(() => _remaining = left.isNegative ? Duration.zero : left);
    }
    tick();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  bool get _isExpired => _remaining != null && _remaining! <= Duration.zero;

  Future<void> _confirmRefresh() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tạo mã mới?'),
        content: const Text(
          'Mã QR hiện tại sẽ không còn được hệ thống coi là đang chờ thanh toán. '
          'Nếu bạn đã chuyển tiền bằng mã này, KHÔNG cần tạo mã mới.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Tạo mã mới')),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _refreshing = true);
    try {
      await _loadIntent(ref.read(balancesServiceProvider).createPaymentIntent(widget.settlementId, refresh: true));
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  String? _errorCodeText(Object e) {
    final inner = e is DioException ? e.error : e;
    return inner is ApiException ? inner.errorCode : null;
  }

  Future<void> _markPaid() async {
    setState(() => _markingPaid = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(balancesServiceProvider).markPaid(widget.settlementId);
      ref.invalidate(settlementDetailProvider(widget.settlementId));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(settlementErrorMessage(_errorCodeText(e)))));
    } finally {
      if (mounted) setState(() => _markingPaid = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Thanh toán trong hệ thống')),
      body: FutureBuilder<void>(
        future: _creating,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  settlementErrorMessage(_errorCodeText(snapshot.error!)),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.error),
                ),
              ),
            );
          }
          final intent = _intent;
          if (intent == null) return const SizedBox.shrink(); // future đã done và không lỗi thì luôn có giá trị
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text('Chuyển cho ${widget.payeeName}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  formatVndForDisplay(widget.amount),
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 24),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: QrImageView(data: intent.qrPayload, size: 240),
                    ),
                    if (_isExpired)
                      Container(
                        width: 272,
                        height: 272,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text('Mã đã hết hạn', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: _refreshing ? null : _confirmRefresh,
                              child: _refreshing
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('Tạo mã mới'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_remaining != null)
                  _isExpired
                      ? Text('Mã đã hết hạn', style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600))
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Hết hạn sau ${_formatRemaining(_remaining!)}',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: _refreshing ? null : _confirmRefresh,
                              child: Text('Tạo mã mới', style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                // Mã tham chiếu của intent đã hết hạn không còn nên đưa cho người trả dùng —
                // ẩn cùng lúc với QR để tránh vừa che QR vừa hiện mã cũ bên dưới.
                if (!_isExpired) ...[
                  const SizedBox(height: 4),
                  Text('Quét mã bằng app ngân hàng để chuyển khoản', style: TextStyle(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: intent.refCode));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép mã tham chiếu')));
                      }
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Mã: ${intent.refCode}', style: TextStyle(fontWeight: FontWeight.w600, color: scheme.primary)),
                        const SizedBox(width: 4),
                        Icon(Icons.copy_rounded, size: 14, color: scheme.primary),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Chuyển khoản thủ công thì ghi đúng mã này vào nội dung chuyển khoản.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                ],
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    onPressed: _markingPaid ? null : _markPaid,
                    style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                    child: _markingPaid
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Tôi đã chuyển khoản'),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Bấm sau khi đã chuyển xong để báo ${widget.payeeName} xác nhận.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

String _formatRemaining(Duration d) {
  final minutes = d.inMinutes;
  final seconds = d.inSeconds % 60;
  return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
}
