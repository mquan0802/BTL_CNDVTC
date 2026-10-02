import 'dart:async';
import 'package:flutter/foundation.dart';

/// Hoãn chạy [action] tới khi không còn lần gọi [run] nào mới trong [duration]
/// — dùng cho ô tìm kiếm để không gọi API theo từng ký tự gõ.
class Debouncer {
  Debouncer({this.duration = const Duration(milliseconds: 400)});

  final Duration duration;
  Timer? _timer;

  void run(VoidCallback action) {
    _timer?.cancel();
    _timer = Timer(duration, action);
  }

  void dispose() => _timer?.cancel();
}
