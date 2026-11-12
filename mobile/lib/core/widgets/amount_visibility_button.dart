import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../privacy/amount_visibility.dart';

/// Nút con mắt bật/tắt ẩn số dư và tiền nợ (18.1). Biểu tượng cho biết trạng thái hiện tại:
/// mắt mở = đang hiện, mắt gạch = đang ẩn; bấm để đổi.
class AmountVisibilityButton extends ConsumerWidget {
  const AmountVisibilityButton({super.key, this.color, this.size = 20});

  /// Màu biểu tượng; để trống thì theo theme (dùng `onPrimary` khi đặt trên nền màu chính).
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(amountsHiddenProvider);
    return IconButton(
      tooltip: hidden ? 'Hiện số tiền' : 'Ẩn số tiền',
      visualDensity: VisualDensity.compact,
      iconSize: size,
      color: color,
      icon: Icon(hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
      onPressed: () => ref.read(amountsHiddenProvider.notifier).toggle(),
    );
  }
}
