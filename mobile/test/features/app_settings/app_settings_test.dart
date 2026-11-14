import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/theme/app_theme.dart';
import 'package:group_expense/features/app_settings/domain/app_settings.dart';

void main() {
  test('màu nhạt (Xanh sữa…) giữ đúng độ nhạt ở giao diện sáng, màu đậm cũ không đổi cách sinh', () {
    final pastel = [for (final c in appPrimaryColors) if (AppTheme.isPastel(colorFromHex(c.hex))) c.hex];
    expect(pastel, ['#C8E6C9', '#B2DFDB', '#B2EBF2', '#BBDEFB']);

    // tonalSpot ép mọi seed cùng sắc về một bảng — Xanh sữa sẽ trùng Xanh ngọc nếu không đổi biến thể.
    final milk = AppTheme.light(colorFromHex('#B2DFDB')).colorScheme;
    final teal = AppTheme.light(colorFromHex('#26A69A')).colorScheme;
    expect(milk.primaryContainer, isNot(teal.primaryContainer));
    expect(AppTheme.isPastel(milk.primaryContainer), isTrue);
  });

  test('appPrimaryColors khớp contracts/app-colors.json — backend kiểm cùng tệp', () {
    final contract = jsonDecode(File('../contracts/app-colors.json').readAsStringSync()) as List;
    expect(
      [for (final c in appPrimaryColors) {'hex': c.hex, 'label': c.label}],
      [for (final c in contract) Map<String, dynamic>.from(c as Map)],
    );
  });

  test('fromJson đọc đủ trường và đổi mã hex thành màu', () {
    final s = AppSettings.fromJson({
      'appName': 'Chia Tiền',
      'logoUrl': 'https://x/logo.png',
      'primaryColor': '#42A5F5',
      'updatedAt': '2026-11-08T00:00:00.000Z',
    });

    expect(s.appName, 'Chia Tiền');
    expect(s.logoUrl, 'https://x/logo.png');
    expect(s.primaryColor, '#42A5F5');
    expect(s.seedColor, const Color(0xFF42A5F5));
  });

  test('màu ngoài bảng hoặc thiếu trường thì về mặc định, logoUrl null giữ null', () {
    final s = AppSettings.fromJson({'primaryColor': '#123456', 'logoUrl': null});

    expect(s.primaryColor, AppSettings.defaults.primaryColor);
    expect(s.appName, AppSettings.defaults.appName);
    expect(s.logoUrl, isNull);
  });

  test('toJson rồi fromJson ra lại đúng giá trị (bản lưu trên máy)', () {
    const s = AppSettings(appName: 'A', logoUrl: null, primaryColor: '#EC407A');
    final back = AppSettings.fromJson(s.toJson());

    expect([back.appName, back.logoUrl, back.primaryColor], ['A', null, '#EC407A']);
  });
}
