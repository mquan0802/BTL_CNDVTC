import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../data/notifications_api.dart';
import '../domain/notification_models.dart';
import '../../../core/widgets/snack_bar_now.dart';

class NotificationSettingsNotifier extends AsyncNotifier<NotificationSettings> {
  @override
  Future<NotificationSettings> build() => ref.watch(notificationsApiProvider).getSettings();

  /// Lạc quan: đổi công tắc ngay, rồi gọi API. Lỗi thì trả lại như cũ và ném để màn hình báo.
  Future<void> toggle(NotificationSettingItem item, bool enabled) async {
    final before = state.value;
    if (before == null || item.mandatory) return;
    final changed = item.withEnabled(enabled);
    state = AsyncData(before.replacing(changed));
    try {
      await ref.read(notificationsApiProvider).updateSetting(changed);
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
  }
}

final notificationSettingsProvider =
    AsyncNotifierProvider.autoDispose<NotificationSettingsNotifier, NotificationSettings>(
  NotificationSettingsNotifier.new,
);

/// Bật/tắt từng loại thông báo theo kênh. Loại bắt buộc (nhắc nợ) hiện bật và khoá — người dùng nên
/// thấy mình đang nhận gì, kể cả thứ không tắt được (spec Mục 9.1).
class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(notificationSettingsProvider);
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;

    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt thông báo')),
      body: AsyncValueView<NotificationSettings>(
        value: settings,
        onRetry: () => ref.invalidate(notificationSettingsProvider),
        data: (data) {
          if (data.channels.isEmpty) {
            return const EmptyStateView(
              message: 'Hiện chưa có kênh thông báo nào được bật',
              icon: Icons.notifications_off_outlined,
            );
          }
          return ListView(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text('Tắt một loại thì máy không báo nữa, nhưng thông báo vẫn nằm trong hộp thư.'),
              ),
              for (final channel in data.channels) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(channel.label, style: Theme.of(context).textTheme.titleSmall),
                ),
                for (final item in data.items.where((i) => i.channelKey == channel.key))
                  SwitchListTile(
                    key: ValueKey('setting-${item.channelKey}-${item.type}'),
                    title: Text(notificationTypeLabel(item.type)),
                    subtitle: item.mandatory ? const Text('Bắt buộc — không thể tắt') : null,
                    value: item.enabled,
                    onChanged: item.mandatory || offline ? null : (value) => _toggle(context, ref, item, value),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref, NotificationSettingItem item, bool value) async {
    try {
      await ref.read(notificationSettingsProvider.notifier).toggle(item, value);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(userMessage(error))));
      }
    }
  }
}
