import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../profile/presentation/user_profile_notifier.dart';
import 'admin_screen.dart';

/// Chốt client cho route `/admin`: nút vào đã ẩn với người thường, nhưng deep link vẫn mở thẳng được.
/// Chỉ là trải nghiệm — quyền thật do `AdminGuard` phía máy chủ quyết định (403).
/// Chặn TRƯỚC khi dựng AdminScreen để người thường không bắn hàng loạt request quản trị bị 403.
class AdminGate extends ConsumerWidget {
  const AdminGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileNotifierProvider);
    if (profile.value?.isAdmin == true) return const AdminScreen();

    return Scaffold(
      appBar: AppBar(title: const Text('Quản trị')),
      body: Center(
        child: profile.isLoading
            ? const CircularProgressIndicator()
            : const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Bạn không có quyền truy cập trang quản trị.',
                  textAlign: TextAlign.center,
                ),
              ),
      ),
    );
  }
}
