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
/// Nạp Roboto thật có sẵn trong Flutter SDK (cạnh flutter_tester) để đo sát máy Android thật.
Future<void> _loadRealRoboto() async {
  // <flutter>/bin/cache/artifacts/engine/<nền tảng>/flutter_tester → <flutter>/bin/cache/artifacts/material_fonts
  final dir = Directory('${File(Platform.resolvedExecutable).parent.parent.parent.path}/material_fonts');
  if (!dir.existsSync()) {
    throw StateError('Không thấy font Roboto của Flutter SDK ở ${dir.path} — chạy `flutter precache` rồi thử lại');
  }
  final loader = FontLoader('Roboto');
  for (final weight in ['light', 'regular', 'medium', 'bold', 'black']) {
    loader.addFont(File('${dir.path}/roboto-$weight.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await loader.load();
}
