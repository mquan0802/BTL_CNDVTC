import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Khổ mặc định cho MỌI test giao diện: điện thoại Android phổ thông, không phải 800×600 của Flutter —
/// khổ đó rộng hơn mọi điện thoại nên lỗi tràn trên máy thật không bao giờ hiện ra trong test.
/// Test nào cần khổ khác thì tự đặt `tester.view` như cũ (ghi đè cái này).
const phoneSize = Size(360, 740);

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await _loadRealRoboto();
  setUp(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.devicePixelRatio = 3;
    view.physicalSize = phoneSize * 3;
    addTearDown(() {
      view.resetPhysicalSize();
      view.resetDevicePixelRatio();
    });
  });
  await testMain();
}

/// Font mặc định của test vẽ mỗi ký tự rộng 1em — rộng hơn chữ thật ~1,7 lần, báo tràn sai hàng loạt.
/// Nạp Roboto thật để đo sát máy Android thật. Font nằm sẵn trong repo (`test/fonts`, chép từ
/// `material_fonts` của Flutter SDK, giấy phép Apache 2.0) — KHÔNG đọc từ cache SDK: trên CI, SDK lấy từ
/// cache của subosito/flutter-action có thư mục `material_fonts` nhưng thiếu file, làm hỏng mọi test.
/// `flutter test` chạy với thư mục làm việc là gốc package (`mobile/`).
Future<void> _loadRealRoboto() async {
  final loader = FontLoader('Roboto');
  for (final weight in ['light', 'regular', 'medium', 'bold', 'black']) {
    loader.addFont(File('test/fonts/roboto-$weight.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await loader.load();
}
