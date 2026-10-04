import 'package:flutter/material.dart';

import '../error/app_failure.dart';

class AppErrorView extends StatelessWidget {
  const AppErrorView({
    super.key,
    this.failure,
    this.onRetry,
  });

  final Object? failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    // fromDio đổi DioException/ApiException thành thông báo tiếng Việt; không hiện chuỗi kỹ thuật.
    final appFailure = failure == null ? const NetworkFailure() : AppFailure.fromDio(failure!);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 40,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              appFailure.message ?? 'Đã có lỗi xảy ra',
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Thử lại'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
