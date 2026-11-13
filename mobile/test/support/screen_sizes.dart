import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Máy nhỏ nhất còn phổ biến.
const smallPhone = Size(320, 568);

/// Điện thoại xoay ngang — app không khoá xoay màn hình.
const landscapePhone = Size(740, 360);

/// Đặt khổ máy (và cỡ chữ hệ thống) cho MỘT test — ghi đè khổ điện thoại mặc định ở flutter_test_config.
/// Lỗi tràn giao diện tự làm test hỏng, nên chỉ cần dựng màn ở khổ này là đủ để kiểm.
void useScreen(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = size * 3;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}
