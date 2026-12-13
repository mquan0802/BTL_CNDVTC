import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/ekyc/presentation/capture_selfie.dart';

CameraDescription _cam(String name, CameraLensDirection direction) =>
    CameraDescription(name: name, lensDirection: direction, sensorOrientation: 0);

void main() {
  test('ưu tiên camera trước', () {
    final front = _cam('front', CameraLensDirection.front);
    expect(pickCamera([_cam('back', CameraLensDirection.back), front]), front);
  });

  test('laptop chỉ có một webcam thì dùng nó', () {
    final webcam = _cam('webcam', CameraLensDirection.external);
    expect(pickCamera([webcam]), webcam);
  });

  test('không có camera trả null', () {
    expect(pickCamera([]), isNull);
  });
}
