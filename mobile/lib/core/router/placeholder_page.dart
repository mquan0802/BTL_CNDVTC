import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../error/app_failure.dart';
import '../network/api_exception.dart';
import '../network/dio_client.dart';

/// Màn hình tạm của bộ khung.
///
/// Mục đích duy nhất: kiểm tra rằng ứng dụng gọi được backend qua đúng bộ khung
/// mạng đã dựng (Dio + interceptor + ApiException). Khi nhóm bắt đầu làm màn
/// hình thật, hãy xoá file này cùng route trỏ tới nó.
class PlaceholderPage extends ConsumerStatefulWidget {
  const PlaceholderPage({super.key});

  @override
  ConsumerState<PlaceholderPage> createState() => _PlaceholderPageState();
}

class _PlaceholderPageState extends ConsumerState<PlaceholderPage> {
  String? _result;
  bool _loading = false;

  Future<void> _checkBackend() async {
    setState(() {
      _loading = true;
      _result = null;
    });

    try {
      final dio = ref.read(dioProvider);
      final response = await dio.get<Map<String, dynamic>>('/health');
      setState(() => _result = 'Kết nối thành công: ${response.data}');
    } on DioException catch (e) {
      final error = e.error;
      setState(() {
        _result = error is ApiException
            ? 'Lỗi: ${error.message} (${error.errorCode})'
            : 'Lỗi: ${userMessage(e)}';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Bộ khung dự án')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Quản lý chi tiêu nhóm',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Đây là màn hình tạm. Hãy xoá nó khi bắt đầu làm tính năng thật.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Địa chỉ API', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 4),
                    SelectableText(AppConfig.apiBaseUrl),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _loading ? null : _checkBackend,
              child: _loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Kiểm tra kết nối backend'),
            ),
            if (_result != null) ...[
              const SizedBox(height: 16),
              SelectableText(_result!, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}
