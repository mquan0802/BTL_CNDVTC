import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/error/app_failure.dart';
import '../data/identity_service.dart';

/// Quét mặt xác nhận trước thao tác nhạy cảm (eKYC EK-02). Trả token khi đạt, `null` khi người dùng huỷ.
///
/// shortcut: chụp một ảnh bằng camera trước, chưa có thử thách liveness trên máy (ML Kit) — máy chủ/nhà cung cấp
/// eKYC chấm liveness. Nâng cấp khi tích hợp nhà cung cấp thật.
Future<String?> showStepUpDialog(
  BuildContext context, {
  required String purpose,
  required String reason,
  String? subjectId,
}) =>
    showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _StepUpDialog(purpose: purpose, reason: reason, subjectId: subjectId),
    );

class _StepUpDialog extends ConsumerStatefulWidget {
  const _StepUpDialog({required this.purpose, required this.reason, this.subjectId});

  final String purpose;
  final String reason;
  final String? subjectId;

  @override
  ConsumerState<_StepUpDialog> createState() => _StepUpDialogState();
}

class _StepUpDialogState extends ConsumerState<_StepUpDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _scan() async {
    final selfie = await ImagePicker().pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 1024,
      imageQuality: 85,
    );
    if (selfie == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(identityServiceProvider).stepUp(
            selfie: selfie,
            purpose: widget.purpose,
            subjectId: widget.subjectId,
          );
      if (!mounted) return;
      if (result.passed) {
        Navigator.of(context).pop(result.token);
        return;
      }
      setState(() => _error = '${rejectReasonMessage(result.rejectReason ?? '')} '
          'Còn ${result.attemptsLeft} lần thử trong 24 giờ.');
    } catch (e) {
      if (mounted) setState(() => _error = userMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      icon: Icon(Icons.face_retouching_natural_rounded, color: colors.primary, size: 40),
      title: const Text('Xác nhận bằng khuôn mặt'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.reason, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          const Text(
            'Nhìn thẳng vào camera trước, đủ sáng, không đeo khẩu trang.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: colors.error)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Hủy')),
        FilledButton.icon(
          onPressed: _busy ? null : _scan,
          icon: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.camera_front_rounded),
          label: Text(_error == null ? 'Quét khuôn mặt' : 'Quét lại'),
        ),
      ],
    );
  }
}
