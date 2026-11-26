import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

typedef LogBatchSender = Future<void> Function(List<Map<String, Object?>> batch);

/// Gom log warn/error rồi gửi theo lô lên Better Stack (HTTP API, JSON, trả 202).
/// Tài liệu: https://betterstack.com/docs/logs/ingesting-data/http/logs/
///
/// Không bao giờ ghi log về lỗi của chính nó — ghi qua AppLogger sẽ thành vòng lặp vô hạn.
/// ponytail: log còn trong bộ đệm mất khi app bị tắt hẳn trong vòng [flushDelay]; cần chắc chắn thì lưu đệm xuống Hive.
class RemoteLogSink {
  RemoteLogSink(
    this._send, {
    this.flushDelay = const Duration(seconds: 5),
    this.retryDelay = const Duration(minutes: 1),
    this.batchSize = 50,
    this.maxBuffered = 200,
  });

  final LogBatchSender _send;
  final Duration flushDelay;

  /// Sau một lần gửi hỏng: không gõ cửa mỗi 5 giây khi đang mất mạng.
  final Duration retryDelay;
  final int batchSize;

  /// Mất mạng lâu thì chỉ giữ chừng này dòng mới nhất, không để bộ đệm phình mãi.
  final int maxBuffered;

  final List<Map<String, Object?>> _buffer = [];
  Timer? _timer;
  bool _sending = false;

  /// Chỉ có ở bản release VÀ khi lúc build truyền đủ token + host; ngoài ra trả null (không gửi gì).
  static RemoteLogSink? fromEnvironment() {
    const token = String.fromEnvironment('BETTER_STACK_SOURCE_TOKEN');
    const host = String.fromEnvironment('BETTER_STACK_INGESTING_HOST');
    if (!kReleaseMode || token.isEmpty || host.isEmpty) return null;

    // Dio riêng, không qua dioProvider: không gắn JWT người dùng sang máy chủ ngoài,
    // và lỗi gửi log không đi vào interceptor ghi log (tránh vòng lặp).
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: {'Authorization': 'Bearer $token'},
      contentType: Headers.jsonContentType,
    ));
    final url = host.startsWith('http') ? host : 'https://$host';
    return RemoteLogSink((batch) => dio.post<void>(url, data: batch));
  }

  void add(Map<String, Object?> record) {
    _buffer.add(record);
    _trim();
    if (_buffer.length >= batchSize) {
      unawaited(flush());
    } else {
      _timer ??= Timer(flushDelay, () => unawaited(flush()));
    }
  }

  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (_sending || _buffer.isEmpty) return;
    _sending = true;
    final batch = List.of(_buffer.take(batchSize));
    _buffer.removeRange(0, batch.length);
    var failed = false;
    try {
      await _send(batch);
    } on Object {
      // Gửi hỏng (mất mạng, máy chủ log lỗi): trả lô về đầu hàng, chờ lâu hơn rồi gửi lại.
      failed = true;
      _buffer.insertAll(0, batch);
      _trim();
    } finally {
      _sending = false;
    }
    if (_buffer.isNotEmpty) _timer ??= Timer(failed ? retryDelay : flushDelay, () => unawaited(flush()));
  }

  void _trim() {
    if (_buffer.length > maxBuffered) _buffer.removeRange(0, _buffer.length - maxBuffered);
  }
}
