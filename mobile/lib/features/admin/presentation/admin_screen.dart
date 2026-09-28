import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../share_channels/data/share_channels_service.dart';
import 'share_channel_form_screen.dart';

final _adminChannelsProvider = FutureProvider.autoDispose<List<ShareChannel>>(
  (ref) => ref.watch(shareChannelsServiceProvider).adminListAll(),
);

/// Màn quản trị (Mục 7.10) — chỉ hiện với admin. Lát cắt này chỉ có cấu hình
/// kênh chia sẻ; hai khối còn lại là placeholder.
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  Future<void> _openForm(BuildContext context, WidgetRef ref, [ShareChannel? channel]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ShareChannelFormScreen(channel: channel)),
    );
    if (saved == true) ref.invalidate(_adminChannelsProvider);
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref, ShareChannel channel, bool enabled) async {
    try {
      await ref.read(shareChannelsServiceProvider).adminUpdate(channel.id, {'enabled': enabled});
      ref.invalidate(_adminChannelsProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Không cập nhật được: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final channelsAsync = ref.watch(_adminChannelsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Quản trị')),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Thêm kênh chia sẻ',
        onPressed: () => _openForm(context, ref),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          const Text('Kênh chia sẻ liên kết kết bạn', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          channelsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => Text('Không tải được danh sách kênh: $err'),
            data: (channels) => Card(
              child: Column(
                children: [
                  for (final channel in channels)
                    ListTile(
                      title: Text(channel.label),
                      subtitle: Text('${channel.key} · ${channel.launchType}'),
                      onTap: () => _openForm(context, ref, channel),
                      trailing: Switch(
                        value: channel.enabled,
                        onChanged: (value) => _toggle(context, ref, channel, value),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _ComingSoonCard(title: 'Cấu hình hệ thống', icon: Icons.settings_outlined),
          const _ComingSoonCard(title: 'Đẩy thông báo', icon: Icons.notifications_active_outlined),
        ],
      ),
    );
  }
}

class _ComingSoonCard extends StatelessWidget {
  const _ComingSoonCard({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        enabled: false,
        leading: Icon(icon),
        title: Text(title),
        subtitle: const Text('Đang trong quá trình phát triển'),
      ),
    );
  }
}
