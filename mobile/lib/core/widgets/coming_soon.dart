import 'package:flutter/material.dart';

/// Phản hồi chung cho nút đã có chỗ trên giao diện nhưng tính năng chưa làm — bấm phải thấy
/// app đáp lại, không được im lặng như bị đơ.
void showComingSoon(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Tính năng đang được phát triển')));
}
