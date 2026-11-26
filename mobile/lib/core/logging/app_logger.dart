import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import 'remote_log_sink.dart';

/// Mức độ nghiêm trọng của một dòng log.
enum LogLevel { debug, info, warning, error }

/// Logger dùng chung cho toàn ứng dụng.
///
/// Dùng `AppLogger` thay cho `print`. Lý do: `print` không có mức độ, không có
/// ngữ cảnh, và vẫn in ra trong bản phát hành.
///
/// - Bản phát triển: in ra DevTools (lỗi in thêm ra terminal), không gửi đi đâu.
/// - Bản phát hành: KHÔNG in ra console/logcat; warn và error gửi lên Better Stack
///   (chỉ khi lúc build có truyền token — xem [RemoteLogSink.fromEnvironment]).
class AppLogger {
  const AppLogger._();

  static RemoteLogSink? _remote = RemoteLogSink.fromEnvironment();

  @visibleForTesting
  static set remote(RemoteLogSink? sink) => _remote = sink;

  /// Số build CI (`github.run_number`), để biết lỗi đến từ bản nào.
  static const _build = String.fromEnvironment('BUILD_NUMBER');

  static void debug(String message, {String? context}) =>
      _write(LogLevel.debug, message, context: context);

  static void info(String message, {String? context}) =>
      _write(LogLevel.info, message, context: context);

  static void warning(String message, {String? context}) =>
      _write(LogLevel.warning, message, context: context);

  static void error(
    String message, {
    String? context,
    Object? error,
    StackTrace? stackTrace,
  }) =>
      _write(
        LogLevel.error,
        message,
        context: context,
        error: error,
        stackTrace: stackTrace,
      );

  static void _write(
    LogLevel level,
    String message, {
    String? context,
    Object? error,
    StackTrace? stackTrace,
  }) {
    // Handler lỗi toàn cục lấy chính lỗi làm message → không ghi `error` lặp lại y hệt.
    final detail = error == null || '$error' == message ? null : '$error';

    if (level.index >= LogLevel.warning.index) {
      _remote?.add({
        'dt': DateTime.now().toUtc().toIso8601String(),
        'level': level == LogLevel.error ? 'error' : 'warn',
        'context': context ?? 'App',
        'message': _cap(message, 2000),
        if (detail != null) 'error': _cap(detail, 2000),
        if (stackTrace != null) 'stack': _cap('$stackTrace', 4000),
        'platform': defaultTargetPlatform.name,
        if (_build.isNotEmpty) 'build': _build,
      });
    }

    // Bản phát hành không in gì ra console: log đã lên Better Stack (warn/error), phần còn lại bỏ.
    if (kReleaseMode) return;

    developer.log(
      message,
      name: context ?? 'App',
      level: switch (level) {
        LogLevel.debug => 500,
        LogLevel.info => 800,
        LogLevel.warning => 900,
        LogLevel.error => 1000,
      },
      error: error,
      stackTrace: stackTrace,
    );
    // developer.log chỉ hiện trong DevTools; lỗi in thêm ra terminal của `flutter run` cho dễ thấy.
    if (level == LogLevel.error) {
      debugPrint('[${context ?? 'App'}] $message${detail != null ? ': $detail' : ''}');
    }
  }

  /// Better Stack khuyên mỗi bản ghi dưới 100 KiB; cắt bớt chuỗi dài (thân phản hồi, stack sâu).
  static String _cap(String s, int max) => s.length <= max ? s : '${s.substring(0, max)}…';
}
