import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/theme/app_theme.dart';
import 'package:group_expense/features/app_settings/domain/app_settings.dart';

void main() {
  test('màu nhạt (Xanh sữa…) giữ đúng độ nhạt ở giao diện sáng, không trùng màu đậm cùng sắc', () {
    final pastel = [for (final c in appPrimaryColors) if (AppTheme.isPastel(colorFromHex(c.hex))) c.hex];
    expect(pastel, ['#C8E6C9', '#B2DFDB', '#B2EBF2', '#BBDEFB']);

    // tonalSpot ép mọi seed cùng sắc về một bảng — Xanh sữa sẽ trùng Xanh ngọc nếu không đổi biến thể.
    final milk = AppTheme.light(colorFromHex('#B2DFDB')).colorScheme;
    final teal = AppTheme.light(colorFromHex('#26A69A')).colorScheme;
    expect(milk.primaryContainer, isNot(teal.primaryContainer));
    expect(AppTheme.isPastel(milk.primaryContainer), isTrue);
  });

  // Material 3 hạ seed về tông ~40 (Xanh nõn chuối #9CCC65 ra xanh rêu) — khối tô màu phải dùng đúng màu admin chọn.
  test('khối tô màu dùng đúng màu đã chọn; chữ trên khối tự chọn đen/trắng', () {
    for (final c in appPrimaryColors) {
      final seed = colorFromHex(c.hex);
      final theme = AppTheme.light(seed);
      final brand = theme.extension<BrandColors>()!;
      expect(brand.fill, seed, reason: c.label);
      expect(theme.filledButtonTheme.style!.backgroundColor!.resolve({}), seed, reason: c.label);
      expect(theme.floatingActionButtonTheme.backgroundColor, seed, reason: c.label);
      expect(theme.switchTheme.trackColor!.resolve({WidgetState.selected}), seed, reason: c.label);
      expect(_contrast(brand.onFill, seed), greaterThanOrEqualTo(4.5), reason: c.label);
    }
    expect(BrandColors.readableOn(colorFromHex('#9CCC65')), isNot(Colors.white));
    // Nút tròn công tắc: trắng trên màu thường, tông đậm trên màu pastel — không phải đen.
    final thumb = AppTheme.light(colorFromHex('#9CCC65')).switchTheme.thumbColor!.resolve({WidgetState.selected});
    expect(thumb, Colors.white);
    final mint = AppTheme.light(colorFromHex('#C8E6C9'));
    expect(mint.switchTheme.thumbColor!.resolve({WidgetState.selected}), mint.colorScheme.primary);
    expect(BrandColors.readableOn(colorFromHex('#5C6BC0')), Colors.white);
  });

  test('chữ màu chủ đạo (colorScheme.primary) đọc được trên nền, với mọi màu trong bảng', () {
    for (final c in appPrimaryColors) {
      final scheme = AppTheme.light(colorFromHex(c.hex)).colorScheme;
      expect(_contrast(scheme.primary, scheme.surface), greaterThanOrEqualTo(4.5), reason: c.label);
    }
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

/// Tỉ lệ tương phản WCAG giữa hai màu.
double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
}
