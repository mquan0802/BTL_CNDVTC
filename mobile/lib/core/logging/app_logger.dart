import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Mức độ nghiêm trọng của một dòng log.
enum LogLevel { debug, info, warning, error }

/// Logger dùng chung cho toàn ứng dụng.
///
/// Dùng `AppLogger` thay cho `print`. Lý do: `print` không có mức độ, không có
/// ngữ cảnh, và vẫn in ra trong bản phát hành. Logger này tự động tắt ở bản
/// phát hành (`kReleaseMode`), trừ log lỗi.
class AppLogger {
  const AppLogger._();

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
    // Bản phát hành chỉ giữ lại log lỗi để tránh lộ thông tin và tốn hiệu năng.
    if (kReleaseMode && level != LogLevel.error) return;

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
    // developer.log chỉ hiện trong DevTools — bản release không có DevTools nên lỗi mất dấu.
    // debugPrint đi ra stdout → logcat (tag `flutter`) ở mọi chế độ build.
    // ponytail: chỉ có trên máy; cần log tập trung thì thêm Crashlytics/Sentry.
    if (level == LogLevel.error) {
      debugPrint('[${context ?? 'App'}] $message${error != null ? ': $error' : ''}');
    }
  }
}
