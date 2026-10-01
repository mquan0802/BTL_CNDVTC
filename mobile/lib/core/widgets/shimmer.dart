import 'package:flutter/material.dart';

/// Hiệu ứng "quét sáng" kiểu Facebook skeleton loading.
///
/// Không dùng package ngoài — chỉ là 1 gradient chạy qua [child] bằng
/// `ShaderMask`, đủ cho nhu cầu hiện tại.
class Shimmer extends StatefulWidget {
  const Shimmer({required this.child, super.key});

  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final slide = _controller.value * 2 - 1; // -1 → 1
        return ShaderMask(
          shaderCallback: (bounds) => LinearGradient(
            colors: const [Color(0xFFE0E0E0), Color(0xFFF5F5F5), Color(0xFFE0E0E0)],
            stops: const [0.35, 0.5, 0.65],
            begin: Alignment(-1 - slide, 0),
            end: Alignment(1 - slide, 0),
          ).createShader(bounds),
          child: child,
        );
      },
    );
  }
}

/// Khối chữ nhật bo góc dùng làm placeholder bên trong [Shimmer].
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({required this.width, required this.height, this.borderRadius = 6, super.key});

  final double width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: Colors.grey, borderRadius: BorderRadius.circular(borderRadius)),
    );
  }
}

/// Dòng danh sách placeholder dùng chung cho các item dạng icon + chữ (khoản
/// chi, nhật ký...). Không cần khớp pixel-perfect từng nơi dùng, chỉ cần đúng
/// khối hình chung để lúc data về không bị "nhảy" bố cục.
class SkeletonListTile extends StatelessWidget {
  const SkeletonListTile({this.trailingWidth, super.key});

  final double? trailingWidth;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(16)),
      child: Shimmer(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SkeletonBox(width: 44, height: 44, borderRadius: 12),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 140, height: 14),
                  SizedBox(height: 6),
                  SkeletonBox(width: 180, height: 10),
                ],
              ),
            ),
            if (trailingWidth != null) ...[
              const SizedBox(width: 12),
              SkeletonBox(width: trailingWidth!, height: 14),
            ],
          ],
        ),
      ),
    );
  }
}

/// Khối "nhãn + ô nhập" placeholder cho các form đang tải (VD form khoản chi
/// chờ tải chi tiết nhóm trước khi hiện danh sách người trả/chia tiền).
class SkeletonFormField extends StatelessWidget {
  const SkeletonFormField({this.labelWidth = 90, super.key});

  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: labelWidth, height: 12),
          const SizedBox(height: 8),
          const SkeletonBox(width: double.infinity, height: 44, borderRadius: 8),
        ],
      ),
    );
  }
}
