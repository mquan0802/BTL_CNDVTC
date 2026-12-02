import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/format/formatters.dart';
import '../../../core/network/api_exception.dart';
import '../../bank_listener/data/bank_listener_bridge.dart';
import '../../bank_listener/presentation/listener_hints.dart';
import '../data/balances_service.dart';
import '../domain/settlement_detail.dart';
import 'settlement_error_messages.dart';
import 'settlement_providers.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Màn QR của luồng "Thanh toán trong hệ thống" (spec Mục 1, Mục 4.7).
///
/// Sinh mã VietQR thật ngay khi mở màn. Trong lúc màn còn mở, hỏi lại trạng thái thanh toán mỗi 3
/// giây (spec cổng lắng nghe Mục 9.1b): listener trên máy người trả hoặc người nhận có thể đẩy nó
/// sang "đang xử lý" hay "hoàn tất" mà không ai bấm gì. Nút "Tôi đã chuyển khoản" luôn có khi còn
/// PENDING (Mục 9.3) — listener là thứ tăng tốc, không phải điều kiện để hệ thống chạy.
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

  // ponytail (spec Mục 9.1b): hỏi lại mỗi 3 giây thay vì WebSocket/FCM. Màn này sống vài chục giây
  // và chỉ một người mở; cần phản hồi tức thì ở nhiều màn khác thì mới tính tới kênh đẩy.
  Timer? _pollTimer;
  bool _polling = false;
  String _status = 'PENDING';
  DateTime? _awaitingSince;
  DateTime? _confirmedAt;

  @override
  void initState() {
    super.initState();
    _creating = _loadIntent(ref.read(balancesServiceProvider).createPaymentIntent(widget.settlementId));
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  bool get _isFinal => const {'COMPLETED', 'REJECTED', 'CANCELLED'}.contains(_status);

  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    try {
      final detail = await ref.read(balancesServiceProvider).getSettlement(widget.settlementId);
      if (!mounted) return;
      final changed = detail.status != _status;
      // setState cả khi không đổi: câu "đang xử lý" đổi theo thời gian trôi.
      setState(() {
        _status = detail.status;
        _confirmedAt = detail.confirmedAt;
        // Server không trả mốc vào AWAITING_CONFIRMATION; màn này chỉ mở được từ PENDING nên lần đầu
        // thấy trạng thái đó ở đây là đủ sát để chọn câu chữ.
        if (_status == 'AWAITING_CONFIRMATION') _awaitingSince ??= DateTime.now();
      });
      if (changed) ref.invalidate(settlementDetailProvider(widget.settlementId));
      if (_isFinal) _pollTimer?.cancel();
    } catch (_) {
      // Mất mạng một nhịp: lượt sau hỏi lại, không làm phiền người dùng.
    } finally {
      _polling = false;
    }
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
    // Mã đã hết hạn thì không còn gì để "mất" — lời nhắc "đã chuyển thì đừng tạo mới" nằm sẵn trên thẻ.
    if (!_isExpired) {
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
      if (confirmed != true || !mounted) return;
    }
    setState(() => _refreshing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _loadIntent(ref.read(balancesServiceProvider).createPaymentIntent(widget.settlementId, refresh: true));
    } catch (e) {
      messenger.showSnackBarNow(SnackBar(content: Text(_errorText(e))));
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  String? _errorCodeText(Object e) {
    final inner = e is DioException ? e.error : e;
    return inner is ApiException ? inner.errorCode : null;
  }

  /// PAYMENT_QR_ACTIVE: máy chủ đã ghi sẵn số phút phải chờ trong câu báo — dùng nguyên văn.
  String _errorText(Object e) {
    final inner = e is DioException ? e.error : e;
    if (inner is ApiException && inner.errorCode == 'PAYMENT_QR_ACTIVE') return inner.message;
    return settlementErrorMessage(_errorCodeText(e));
  }

  Future<void> _markPaid() async {
    setState(() => _markingPaid = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(balancesServiceProvider).markPaid(widget.settlementId);
      // Rời màn giữa chừng: `ref` hết dùng được — đã thành công, đừng biến thành câu báo lỗi.
      if (!mounted) return;
      ref.invalidate(settlementDetailProvider(widget.settlementId));
      Navigator.of(context).pop(true);
    } catch (e) {
      messenger.showSnackBarNow(SnackBar(content: Text(settlementErrorMessage(_errorCodeText(e)))));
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
                if (_status == 'PENDING') ..._qrBlock(intent, scheme) else _statusPanel(scheme),
                const SizedBox(height: 32),
                ..._bottom(scheme),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Thay hẳn chỗ QR (không phủ mờ lên mã cũ): QR và mã tham chiếu đã hết hạn không nên lộ ra
  /// cho người trả quét/ghi nhầm.
  Widget _expiredPanel(ColorScheme scheme) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: scheme.secondaryContainer,
              child: Icon(Icons.timer_off_outlined, size: 32, color: scheme.onSecondaryContainer),
            ),
            const SizedBox(height: 16),
            const Text('Mã QR đã hết hạn', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              'Mã chỉ dùng được trong thời gian ngắn để tránh chuyển nhầm. '
              'Tạo mã mới để tiếp tục thanh toán.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.tonalIcon(
                onPressed: _refreshing ? null : _confirmRefresh,
                icon: _refreshing
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh_rounded),
                label: const Text('Tạo mã mới'),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Đã chuyển bằng mã cũ? Không cần tạo mã mới — bấm "Tôi đã chuyển khoản" bên dưới.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      );

  List<Widget> _qrBlock(PaymentIntent intent, ColorScheme scheme) => _isExpired
      ? [_expiredPanel(scheme)]
      : [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: QrImageView(data: intent.qrPayload, size: 240),
          ),
          const SizedBox(height: 12),
          if (_remaining != null)
            Row(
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
          const SizedBox(height: 4),
          Text('Quét mã bằng app ngân hàng để chuyển khoản', style: TextStyle(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: intent.refCode));
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBarNow(const SnackBar(content: Text('Đã sao chép mã tham chiếu')));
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
        ];

  /// Thay chỗ QR khi thanh toán đã rời PENDING — không để người trả quét lại một mã đã trả.
  Widget _statusPanel(ColorScheme scheme) {
    final (IconData icon, String title, String? detail) = switch (_status) {
      'AWAITING_CONFIRMATION' => (
          Icons.check_circle_outline_rounded,
          paymentProgressLabel(DateTime.now().difference(_awaitingSince ?? DateTime.now()), widget.payeeName),
          'Không cần quét lại mã.',
        ),
      'COMPLETED' => (
          Icons.celebration_rounded,
          'Hoàn tất',
          _confirmedAt == null ? null : 'Đã hoàn tất lúc ${formatDateTimeForDisplay(_confirmedAt!)}',
        ),
      _ => (
          Icons.info_outline_rounded,
          'Thanh toán đã kết thúc',
          'Nếu bạn đã chuyển tiền, hãy báo ${widget.payeeName} để hoàn lại.',
        ),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Icon(icon, size: 48, color: scheme.onPrimaryContainer),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: scheme.onPrimaryContainer),
          ),
          if (detail != null) ...[
            const SizedBox(height: 4),
            Text(detail, textAlign: TextAlign.center, style: TextStyle(color: scheme.onPrimaryContainer)),
          ],
        ],
      ),
    );
  }

  /// Spec Mục 9.3: PENDING → nút bấm được; AWAITING → nút dạng chờ, không bấm được; kết thúc → "Xong".
  List<Widget> _bottom(ColorScheme scheme) {
    final note = TextStyle(fontSize: 12, color: scheme.onSurfaceVariant);
    final shape = FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)));
    Widget wide(Widget child) => SizedBox(width: double.infinity, height: 52, child: child);

    if (_isFinal) {
      return [wide(FilledButton(onPressed: () => Navigator.of(context).pop(true), style: shape, child: const Text('Xong')))];
    }
    if (_status == 'AWAITING_CONFIRMATION') {
      return [wide(FilledButton(onPressed: null, style: shape, child: const Text('Đã báo chuyển khoản')))];
    }
    final hint = payerQrHint(ref.watch(listenerStatusProvider).value ?? ListenerStatus.unsupported);
    return [
      wide(
        FilledButton(
          onPressed: _markingPaid ? null : _markPaid,
          style: shape,
          child: _markingPaid
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Tôi đã chuyển khoản'),
        ),
      ),
      const SizedBox(height: 8),
      Text('Bấm sau khi đã chuyển xong để báo ${widget.payeeName} xác nhận.', textAlign: TextAlign.center, style: note),
      if (hint != null) ...[
        const SizedBox(height: 12),
        Text(hint, textAlign: TextAlign.center, style: note.copyWith(color: scheme.error)),
      ],
    ];
  }
}

String _formatRemaining(Duration d) {
  final minutes = d.inMinutes;
  final seconds = d.inSeconds % 60;
  return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
}
