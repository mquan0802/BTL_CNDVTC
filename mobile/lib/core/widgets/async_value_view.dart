import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_error_view.dart';
import 'empty_state_view.dart';

class AsyncValueView<T> extends StatelessWidget {
  const AsyncValueView({
    required this.value,
    required this.data,
    super.key,
    this.empty,
    this.onRetry,
    this.loading,
  });

  final AsyncValue<T> value;
  final Widget Function(T value) data;
  final bool Function(T value)? empty;
  final VoidCallback? onRetry;

  /// Giao diện khi đang tải — mặc định spinner giữa màn. Truyền vào để hiện
  /// skeleton đúng hình khối màn thật (kiểu Facebook) thay vì spinner chung.
  final WidgetBuilder? loading;

  @override
  Widget build(BuildContext context) {
    return value.when(
      loading: () => loading?.call(context) ?? const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => AppErrorView(
        failure: error,
        onRetry: onRetry,
      ),
      data: (value) => empty?.call(value) == true
          ? const EmptyStateView()
          : data(value),
    );
  }
}
