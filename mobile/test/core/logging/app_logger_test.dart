import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/logging/app_logger.dart';
import 'package:group_expense/core/logging/remote_log_sink.dart';

void main() {
  test('bản debug: log lỗi in ra terminal qua debugPrint, log info thì không', () {
    final printed = <String?>[];
    final original = debugPrint;
    debugPrint = (message, {wrapWidth}) => printed.add(message);
    addTearDown(() => debugPrint = original);

    AppLogger.error('Google Sign-In thất bại', context: 'AuthService', error: 'sign_in_failed, mã 10');
    AppLogger.info('không in');

    expect(printed, ['[AuthService] Google Sign-In thất bại: sign_in_failed, mã 10']);
  });

  test('log gửi đi: bỏ `error` khi trùng message, giữ khi khác', () async {
    final sent = <Map<String, Object?>>[];
    final sink = RemoteLogSink((batch) async => sent.addAll(batch));
    AppLogger.remote = sink;
    addTearDown(() => AppLogger.remote = null);

    final bug = RangeError('Valid value range is empty: 0');
    AppLogger.error('$bug', context: 'FlutterError', error: bug);
    AppLogger.error('Tải nhóm thất bại', error: bug);
    await sink.flush();

    expect(sent[0].containsKey('error'), isFalse);
    expect(sent[0]['message'], '$bug');
    expect(sent[1]['error'], '$bug');
  });
}
