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
  });

  final AsyncValue<T> value;
  final Widget Function(T value) data;
  final bool Function(T value)? empty;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return value.when(
      loading: () => const Center(child: CircularProgressIndicator()),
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
