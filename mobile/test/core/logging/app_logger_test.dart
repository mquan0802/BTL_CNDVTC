import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/logging/app_logger.dart';

void main() {
  test('log lỗi in qua debugPrint để bản release có dòng trong logcat', () {
    final printed = <String?>[];
    final original = debugPrint;
    debugPrint = (message, {wrapWidth}) => printed.add(message);
    addTearDown(() => debugPrint = original);

    AppLogger.error('Google Sign-In thất bại', context: 'AuthService', error: 'sign_in_failed, mã 10');
    AppLogger.info('không in');

    expect(printed, ['[AuthService] Google Sign-In thất bại: sign_in_failed, mã 10']);
  });
}
