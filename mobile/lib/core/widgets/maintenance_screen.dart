import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_config.dart';

/// Màn hình chặn toàn bộ ứng dụng khi bật [AppConfig.maintenanceMode] hoặc máy chủ trả 503 `MAINTENANCE`.
///
/// Không cho quay lại bằng nút back — người dùng chỉ có thể thoát app.
class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({super.key, this.message = AppConfig.maintenanceMessage});

  /// Lời nhắn từ máy chủ (`MAINTENANCE_MESSAGE` backend), mặc định lấy từ lúc build.
  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: colorScheme.surface,
        body: SafeArea(
          // Cuộn được khi màn thấp (xoay ngang, chữ phóng to) — nút không bị đẩy ra ngoài.
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.build_circle_outlined,
                    size: 96,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Ứng dụng đang bảo trì',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton(
                    onPressed: () => SystemNavigator.pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorScheme.primary,
                      foregroundColor: colorScheme.onPrimary,
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    child: const Text('Thoát ứng dụng'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
