import 'dart:async';
import 'dart:io' show HttpDate;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/local_store.dart';

/// `offset = giờ máy chủ − giờ máy`, lấy từ header `Date` của mọi phản hồi (spec G3-8, Mục 4.3).
/// Mốc thời gian gắn vào thao tác sửa/xóa = giờ máy + offset, để so "bên sửa sau thắng" với `updatedAt` của máy chủ.
class ClockOffset {
  ClockOffset({Duration initial = Duration.zero, DateTime Function()? deviceNow, this.onChanged})
      : _offset = initial,
        _deviceNow = deviceNow ?? DateTime.now;

  Duration _offset;
  final DateTime Function() _deviceNow;
  final void Function(Duration)? onChanged;

  Duration get offset => _offset;

  DateTime now() => _deviceNow().toUtc().add(_offset);

  void observe(DateTime serverTime) {
    final next = serverTime.toUtc().difference(_deviceNow().toUtc());
    if ((next - _offset).abs() < const Duration(seconds: 1)) return;
    _offset = next;
    onChanged?.call(next);
  }

  static Future<ClockOffset> load(LocalStore store) async {
    final json = await store.get(Boxes.syncMeta, Boxes.clockKey);
    return ClockOffset(
      initial: Duration(milliseconds: json?['offsetMs'] as int? ?? 0),
      onChanged: (d) => unawaited(store.putAll(Boxes.syncMeta, {
        Boxes.clockKey: {'offsetMs': d.inMilliseconds},
      })),
    );
  }
}

class ClockOffsetInterceptor extends Interceptor {
  ClockOffsetInterceptor(this._clock);

  final ClockOffset _clock;

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    _observe(response.headers.value('date'));
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _observe(err.response?.headers.value('date'));
    handler.next(err);
  }

  void _observe(String? raw) {
    if (raw == null) return;
    try {
      _clock.observe(HttpDate.parse(raw));
    } on Object {
      // Header hỏng: giữ độ lệch cũ.
    }
  }
}

/// `main.dart` override bằng `ClockOffset.load(store)`; test dùng bản trong bộ nhớ.
final clockOffsetProvider = Provider<ClockOffset>((ref) => ClockOffset());
