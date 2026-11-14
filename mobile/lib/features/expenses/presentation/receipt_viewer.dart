import 'package:flutter/material.dart';

/// Mở ảnh hóa đơn dạng hộp nổi giữa màn, nền phía sau mờ đi; chụm hai ngón để phóng to đọc chữ.
/// Chạm ra ngoài hoặc nút X để đóng.
/// [image]: `NetworkImage` cho ảnh đã lưu, `MemoryImage` cho ảnh vừa chọn chưa tải lên (không dùng `FileImage` — không chạy trên web).
Future<void> showReceipt(BuildContext context, ImageProvider image) => showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => ReceiptViewer(image: image),
    );

class ReceiptViewer extends StatelessWidget {
  const ReceiptViewer({required this.image, super.key});

  final ImageProvider image;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(16),
      child: Stack(
        children: [
          InteractiveViewer(
            maxScale: 5,
            child: Image(
              image: image,
              semanticLabel: 'Ảnh hóa đơn',
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : const SizedBox(height: 200, child: Center(child: CircularProgressIndicator())),
              // Ngoại tuyến thì ảnh chưa từng mở sẽ không tải được — báo rõ thay vì ô trống.
              errorBuilder: (context, error, stack) => const Padding(
                padding: EdgeInsets.fromLTRB(24, 56, 24, 24),
                child: Text(
                  'Không tải được ảnh hóa đơn. Kiểm tra kết nối mạng rồi thử lại.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton.filledTonal(
              tooltip: 'Đóng',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}
