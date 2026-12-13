import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Chụp ảnh chân dung, chỉ từ camera. Trên web `image_picker` mở hộp chọn file (tải được ảnh có sẵn),
/// nên web dùng màn chụp webcam riêng. Trả `null` khi người dùng huỷ.
Future<XFile?> captureSelfie(BuildContext context) {
  if (!kIsWeb) {
    return ImagePicker().pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 1024,
      imageQuality: 85,
    );
  }
  return Navigator.of(context).push<XFile>(
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _WebcamScreen()),
  );
}

/// Ưu tiên camera trước; laptop thường chỉ có một webcam, không rõ hướng.
@visibleForTesting
CameraDescription? pickCamera(List<CameraDescription> cameras) {
  if (cameras.isEmpty) return null;
  return cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.front, orElse: () => cameras.first);
}

class _WebcamScreen extends StatefulWidget {
  const _WebcamScreen();

  @override
  State<_WebcamScreen> createState() => _WebcamScreenState();
}

class _WebcamScreenState extends State<_WebcamScreen> {
  CameraController? _controller;
  String? _error;
  bool _taking = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final camera = pickCamera(await availableCameras());
      if (camera == null) throw CameraException('NoCamera', 'Không tìm thấy camera');
      final controller = CameraController(camera, ResolutionPreset.high, enableAudio: false);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } on CameraException catch (e) {
      if (mounted) {
        setState(() => _error = 'Không mở được camera (${e.description ?? e.code}). '
            'Cho phép trình duyệt dùng camera rồi thử lại.');
      }
    }
  }

  Future<void> _take() async {
    final controller = _controller;
    if (controller == null || _taking) return;
    setState(() => _taking = true);
    try {
      final photo = await controller.takePicture();
      if (mounted) Navigator.of(context).pop(photo);
    } on CameraException catch (e) {
      if (mounted) setState(() => _error = 'Chụp không được (${e.description ?? e.code}).');
    } finally {
      if (mounted) setState(() => _taking = false);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Chụp ảnh chân dung'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _error != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                      )
                    : controller == null
                        ? const CircularProgressIndicator()
                        : CameraPreview(controller),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: const Text(
                'Nhìn thẳng vào camera, đủ sáng, không đeo kính hay khẩu trang.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: FilledButton.icon(
                onPressed: controller == null || _taking ? null : _take,
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Chụp'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
