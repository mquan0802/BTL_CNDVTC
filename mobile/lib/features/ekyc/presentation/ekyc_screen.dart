import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/widgets/snack_bar_now.dart';
import '../data/identity_service.dart';
import 'capture_selfie.dart';

enum _Step { consent, front, back, selfie, result }

/// eKYC EK-01 — xác minh danh tính lần đầu: đồng ý → tải ảnh CCCD 2 mặt → chụp chân dung → kết quả.
///
/// shortcut: chân dung chụp bằng camera (`image_picker`; web: webcam qua `camera`), chưa có thử thách
/// chớp mắt/quay đầu bằng ML Kit; chống giả mạo dựa hoàn toàn vào nhà cung cấp eKYC phía máy chủ. Thêm `camera` +
/// `google_mlkit_face_detection` khi cần hướng dẫn người dùng ngay trên máy (thiết kế mục 3.2 bước 4).
class EkycScreen extends ConsumerStatefulWidget {
  const EkycScreen({super.key});

  @override
  ConsumerState<EkycScreen> createState() => _EkycScreenState();
}

class _EkycScreenState extends ConsumerState<EkycScreen> {
  _Step _step = _Step.consent;
  bool _consented = false;
  bool _submitting = false;
  XFile? _front;
  XFile? _back;
  XFile? _selfie;
  VerificationResult? _result;

  Future<void> _capture(_Step step) async {
    final isSelfie = step == _Step.selfie;
    // CCCD tải ảnh có sẵn, giữ nét (QR trên thẻ rất nhỏ); chân dung bắt buộc chụp trực tiếp.
    final file = isSelfie
        ? await captureSelfie(context)
        : await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 3000, maxHeight: 3000, imageQuality: 90);
    if (file == null || !mounted) return;
    setState(() {
      switch (step) {
        case _Step.front:
          _front = file;
        case _Step.back:
          _back = file;
        case _Step.selfie:
          _selfie = file;
        case _Step.consent:
        case _Step.result:
          break;
      }
    });
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      final result = await ref.read(identityServiceProvider).submit(
            cccdFront: _front!,
            cccdBack: _back!,
            selfie: _selfie!,
          );
      ref.invalidate(identityStatusProvider);
      if (mounted) {
        setState(() {
          _result = result;
          _step = _Step.result;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(
          SnackBar(
            content: Text('Gửi xác minh không thành công: ${userMessage(e)}'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _retry() => setState(() {
        _front = _back = _selfie = _result = null;
        _step = _Step.front;
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Xác minh danh tính')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: switch (_step) {
            _Step.consent => _buildConsent(context),
            _Step.front => _buildCapture(
                context,
                step: _Step.front,
                title: 'Bước 1/3 · Mặt trước CCCD',
                hint: 'Ảnh thẻ gắn chip rõ nét, nằm trọn trong ảnh, mã QR ở góc trên không bị loá.',
                icon: Icons.badge_outlined,
                file: _front,
                onNext: () => setState(() => _step = _Step.back),
              ),
            _Step.back => _buildCapture(
                context,
                step: _Step.back,
                title: 'Bước 2/3 · Mặt sau CCCD',
                hint: 'Mặt có chip, rõ nét, nằm trọn trong ảnh.',
                icon: Icons.credit_card_outlined,
                file: _back,
                onNext: () => setState(() => _step = _Step.selfie),
              ),
            _Step.selfie => _buildCapture(
                context,
                step: _Step.selfie,
                title: 'Bước 3/3 · Ảnh chân dung',
                hint: 'Nhìn thẳng camera trước, bỏ kính và khẩu trang, khuôn mặt rõ và đủ sáng.',
                icon: Icons.face_retouching_natural_outlined,
                file: _selfie,
                nextLabel: 'Gửi xác minh',
                onNext: _submit,
              ),
            _Step.result => _buildResult(context, _result!),
          },
        ),
      ),
    );
  }

  Widget _buildConsent(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.verified_user_outlined, size: 56, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 16),
                Text('Gắn hồ sơ uy tín với chính bạn', style: textTheme.titleLarge),
                const SizedBox(height: 12),
                const Text(
                  'Bạn sẽ tải lên ảnh 2 mặt căn cước công dân và chụp một ảnh chân dung. Nhà cung cấp eKYC đối chiếu '
                  'khuôn mặt với ảnh trên CCCD để chắc chắn mỗi hồ sơ uy tín thuộc về một người thật.',
                ),
                const SizedBox(height: 16),
                Text('Dữ liệu được xử lý thế nào', style: textTheme.titleMedium),
                const SizedBox(height: 8),
                const Text('• Ảnh CCCD chỉ dùng để xác minh rồi xoá ngay, không lưu lại.\n'
                    '• Số CCCD không lưu dạng đọc được, chỉ lưu mã băm để một CCCD không gắn hai tài khoản.\n'
                    '• Ảnh chân dung được mã hoá, chỉ dùng để xác nhận lại chính bạn khi đổi tài khoản nhận tiền '
                    'hoặc đồng ý chia sẻ hồ sơ.\n'
                    '• Bạn có thể huỷ xác minh bất cứ lúc nào ở mục Hồ sơ; ảnh chân dung sẽ bị xoá.'),
              ],
            ),
          ),
        ),
        CheckboxListTile(
          value: _consented,
          onChanged: (value) => setState(() => _consented = value ?? false),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Tôi đồng ý cho UyTín xử lý dữ liệu sinh trắc học (khuôn mặt) của tôi như trên.'),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _consented ? () => setState(() => _step = _Step.front) : null,
          child: const Text('Bắt đầu'),
        ),
      ],
    );
  }

  Widget _buildCapture(
    BuildContext context, {
    required _Step step,
    required String title,
    required String hint,
    required IconData icon,
    required XFile? file,
    required VoidCallback onNext,
    String nextLabel = 'Tiếp tục',
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(hint, style: TextStyle(color: colorScheme.onSurfaceVariant)),
        const SizedBox(height: 20),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: file == null
                ? Icon(icon, size: 96, color: colorScheme.onSurfaceVariant)
                : _Preview(file: file),
          ),
        ),
        const SizedBox(height: 20),
        if (file == null)
          FilledButton.icon(
            onPressed: () => _capture(step),
            icon: Icon(step == _Step.selfie ? Icons.photo_camera_outlined : Icons.upload_file_outlined),
            label: Text(step == _Step.selfie ? 'Chụp ảnh' : 'Tải ảnh lên'),
          )
        else
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _submitting ? null : () => _capture(step),
                  child: Text(step == _Step.selfie ? 'Chụp lại' : 'Chọn ảnh khác'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _submitting ? null : onNext,
                  child: _submitting
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(nextLabel),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildResult(BuildContext context, VerificationResult result) {
    final colorScheme = Theme.of(context).colorScheme;
    final passed = result.passed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Spacer(),
        Icon(
          passed ? Icons.verified_rounded : Icons.error_outline_rounded,
          size: 80,
          color: passed ? colorScheme.primary : colorScheme.error,
        ),
        const SizedBox(height: 16),
        Text(
          passed ? 'Đã xác minh danh tính' : 'Chưa xác minh được',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Text(
          passed
              ? 'Hồ sơ uy tín của bạn đã gắn với ${result.status.legalName}.'
              : '${rejectReasonMessage(result.rejectReason!)}\n\nCòn ${result.status.attemptsLeft} lần thử trong 24 giờ.',
          textAlign: TextAlign.center,
        ),
        const Spacer(),
        if (!passed && result.status.attemptsLeft > 0 && result.rejectReason != 'IDENTITY_ALREADY_LINKED') ...[
          FilledButton(onPressed: _retry, child: const Text('Thử lại')),
          const SizedBox(height: 8),
        ],
        OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Đóng')),
      ],
    );
  }
}

/// `Image.file` không chạy trên web, nên đọc byte rồi hiện bằng `Image.memory` ở mọi nền tảng.
class _Preview extends StatelessWidget {
  const _Preview({required this.file});

  final XFile file;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: file.readAsBytes(),
      builder: (context, snapshot) => snapshot.hasData
          ? Image.memory(snapshot.data!, fit: BoxFit.contain)
          : const Center(child: CircularProgressIndicator()),
    );
  }
}

/// Đã xác minh: xem họ tên theo CCCD, ngày xác minh, và huỷ xác minh.
Future<void> showIdentityDetailsDialog(BuildContext context, WidgetRef ref, IdentityStatus status) {
  final verifiedAt = status.verifiedAt;
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Đã xác minh danh tính'),
      content: Text(
        'Họ tên theo CCCD: ${status.legalName}\n'
        '${verifiedAt == null ? '' : 'Xác minh ngày ${verifiedAt.day}/${verifiedAt.month}/${verifiedAt.year}\n'}'
        '\nHuỷ xác minh sẽ xoá ảnh chân dung đã lưu. Bạn cần xác minh lại trước khi đổi tài khoản nhận tiền '
        'hoặc chia sẻ hồ sơ uy tín.',
      ),
      actions: [
        TextButton(
          onPressed: () async {
            try {
              await ref.read(identityServiceProvider).revoke();
              ref.invalidate(identityStatusProvider);
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
            } catch (e) {
              if (dialogContext.mounted) {
                ScaffoldMessenger.of(dialogContext).showSnackBarNow(
                  SnackBar(content: Text('Không huỷ được: ${userMessage(e)}')),
                );
              }
            }
          },
          style: TextButton.styleFrom(foregroundColor: Theme.of(dialogContext).colorScheme.error),
          child: const Text('Huỷ xác minh'),
        ),
        FilledButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Đóng')),
      ],
    ),
  );
}
