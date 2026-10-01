import 'package:flutter/material.dart';

/// Bọc an toàn quanh [DropdownButtonFormField] cho mọi dropdown lấy `items`
/// từ dữ liệu động (API) thay vì 1 danh sách hằng số cố định.
///
/// `DropdownButtonFormField` tự `assert` và làm SẬP CẢ MÀN nếu: (1) 2 item
/// trong `items` trùng `value`, hoặc (2) `initialValue` không khớp đúng 1
/// item. Cả hai đều có thể xảy ra khi dữ liệu server lỗi (VD trùng bản ghi),
/// dù client code không sai gì — widget này khử trùng `items` và bỏ
/// `initialValue` không hợp lệ trước khi đưa vào dropdown thật, để lỗi dữ
/// liệu chỉ làm mất 1 lựa chọn thay vì crash toàn màn.
class SafeDropdownFormField<T> extends StatelessWidget {
  const SafeDropdownFormField({
    required this.items,
    required this.onChanged,
    super.key,
    this.initialValue,
    this.decoration,
    this.hint,
  });

  final T? initialValue;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final InputDecoration? decoration;
  final Widget? hint;

  @override
  Widget build(BuildContext context) {
    final seenValues = <T?>{};
    final dedupedItems = [
      for (final item in items)
        if (seenValues.add(item.value)) item,
    ];
    final safeInitialValue = dedupedItems.any((item) => item.value == initialValue) ? initialValue : null;

    return DropdownButtonFormField<T>(
      initialValue: safeInitialValue,
      decoration: decoration,
      hint: hint,
      items: dedupedItems,
      onChanged: onChanged,
    );
  }
}
