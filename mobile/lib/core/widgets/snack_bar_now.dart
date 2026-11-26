import 'package:flutter/material.dart';

extension ShowSnackBarNow on ScaffoldMessengerState {
  /// Thay thông báo đang hiện thay vì xếp hàng sau nó. `showSnackBar` gốc xếp hàng, mỗi cái 4 giây
  /// → bấm lỗi liên tục (VD: đăng nhập sai mật khẩu) phải chờ hàng chục giây mới hết.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBarNow(SnackBar snackBar) {
    clearSnackBars(); // bỏ hàng đợi, chỉ giữ cái đang hiện
    removeCurrentSnackBar(); // bỏ luôn cái đang hiện, không chờ hiệu ứng ẩn
    return showSnackBar(snackBar);
  }
}
