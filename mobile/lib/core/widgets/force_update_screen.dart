import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Màn chặn toàn bộ app khi máy chủ báo phiên bản quá cũ (426).
///
/// Không có nút back. Có link tải thì nút "Cập nhật" mở link đó; không có thì chỉ cho thoát app.
class ForceUpdateScreen extends StatelessWidget {
  const ForceUpdateScreen({super.key, this.updateUrl});

  final String? updateUrl;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final url = updateUrl;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: colorScheme.surface,
        body: SafeArea(
          // Cuộn được khi màn thấp (xoay ngang, chữ phóng to) — nút Cập nhật không bị đẩy ra ngoài.
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.system_update, size: 96, color: colorScheme.primary),
                  const SizedBox(height: 24),
                  Text(
                    'Cần cập nhật ứng dụng',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: colorScheme.onSurface),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Phiên bản bạn đang dùng đã cũ và không còn được hỗ trợ. '
                    'Vui lòng cập nhật lên bản mới nhất để tiếp tục. Dữ liệu chưa đồng bộ vẫn được giữ lại.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 32),
                  if (url != null)
                    FilledButton.icon(
                      onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
                      icon: const Icon(Icons.download),
                      label: const Text('Cập nhật'),
                    )
                  else
                    FilledButton(
                      onPressed: () => SystemNavigator.pop(),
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
