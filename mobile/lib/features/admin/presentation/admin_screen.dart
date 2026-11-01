import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../share_channels/data/share_channels_service.dart';
import '../data/bank_rules_admin_service.dart';
import 'bank_rule_failures_screen.dart';
import 'bank_rule_form_screen.dart';
import 'share_channel_form_screen.dart';

final _adminChannelsProvider = FutureProvider.autoDispose<List<ShareChannel>>(
  (ref) => ref.watch(shareChannelsServiceProvider).adminListAll(),
);

final _adminBankRulesProvider = FutureProvider.autoDispose<List<BankRule>>(
  (ref) => ref.watch(bankRulesAdminServiceProvider).listAll(),
);

/// Màn quản trị (Mục 7.10) — chỉ hiện với admin. Hai lát cắt đã có: kênh chia sẻ và cấu hình ngân
/// hàng (spec cổng lắng nghe Mục 5); "Đẩy thông báo" còn là placeholder.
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

  Future<void> _openBankRule(BuildContext context, WidgetRef ref, [BankRule? rule]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => BankRuleFormScreen(rule: rule)),
    );
    if (saved == true) ref.invalidate(_adminBankRulesProvider);
  }

  Future<void> _openFailures(BuildContext context, WidgetRef ref, BankRule rule) async {
    await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => BankRuleFailuresScreen(rule: rule)));
    ref.invalidate(_adminBankRulesProvider);
  }

  Future<void> _toggleBankRule(BuildContext context, WidgetRef ref, BankRule rule, bool enabled) async {
    try {
      await ref.read(bankRulesAdminServiceProvider).update(rule.id, {'enabled': enabled});
      ref.invalidate(_adminBankRulesProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Không cập nhật được: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final channelsAsync = ref.watch(_adminChannelsProvider);
    final rulesAsync = ref.watch(_adminBankRulesProvider);
    final scheme = Theme.of(context).colorScheme;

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
          const SizedBox(height: 24),
          Row(
            children: [
              const Expanded(
                child: Text('Cấu hình ngân hàng', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              TextButton.icon(
                onPressed: () => _openBankRule(context, ref),
                icon: const Icon(Icons.add),
                label: const Text('Thêm'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          rulesAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => Text('Không tải được cấu hình ngân hàng: $err'),
            data: (rules) => rules.isEmpty
                ? const Text('Chưa có ngân hàng nào. Hứng mẫu thông báo thật rồi bấm Thêm.')
                : Card(
                    child: Column(
                      children: [
                        for (final rule in rules)
                          ListTile(
                            leading: rule.pendingFailures > 0
                                ? IconButton(
                                    tooltip: '${rule.pendingFailures} sự kiện chưa đọc được',
                                    onPressed: () => _openFailures(context, ref, rule),
                                    icon: Badge(
                                      label: Text('${rule.pendingFailures}'),
                                      child: Icon(Icons.error_outline_rounded, color: scheme.error),
                                    ),
                                  )
                                : const Icon(Icons.account_balance_outlined),
                            title: Text(rule.label),
                            subtitle: Text('${rule.code} · ${rule.channel} · ${rule.packageName}'),
                            onTap: () => _openBankRule(context, ref, rule),
                            trailing: Switch(
                              value: rule.enabled,
                              onChanged: (value) => _toggleBankRule(context, ref, rule, value),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 16),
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
