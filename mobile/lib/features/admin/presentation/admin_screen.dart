import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/offline/cache/cached_fetch.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/widgets/offline_data_note.dart';
import '../../app_settings/data/app_settings_service.dart';
import '../../credit_sharing/data/credit_sharing_service.dart';
import '../../feedback/presentation/feedback_inbox_screen.dart';
import '../../share_channels/data/share_channels_service.dart';
import '../data/bank_rules_admin_service.dart';
import 'announcements_screen.dart';
import 'app_settings_form_screen.dart';
import 'bank_rule_failures_screen.dart';
import 'bank_rule_form_screen.dart';
import 'share_channel_form_screen.dart';
import '../../../core/widgets/snack_bar_now.dart';

final _adminChannelsProvider = FutureProvider.autoDispose<List<ShareChannel>>(
  (ref) {
    ref.refetchOnReconnect();
    return ref.watch(shareChannelsServiceProvider).adminListAll();
  },
);

// Xem được khi offline (bản lưu trên máy); thêm, sửa, bật/tắt thì chặn tới khi có mạng.
final _adminBankRulesProvider = FutureProvider.autoDispose<Cached<List<BankRule>>>((ref) {
  ref.refetchOnReconnect();
  return fetchWithCache(
    store: ref.watch(localStoreProvider),
    key: 'admin_bank_rules',
    fetch: ref.watch(bankRulesAdminServiceProvider).listAll,
    toJson: (rules) => [for (final r in rules) r.toJson()],
    fromJson: (json) => [for (final e in json as List<dynamic>) BankRule.fromJson(e as Map<String, dynamic>)],
  );
});

/// Màn quản trị (Mục 7.10) — chỉ hiện với admin. Hai lát cắt đã có: kênh chia sẻ và cấu hình ngân
/// hàng (spec cổng lắng nghe Mục 5), cùng thông báo hệ thống (spec 2026-11-12).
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
        ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text('Không cập nhật được: ${userMessage(e)}')));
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
        ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text('Không cập nhật được: ${userMessage(e)}')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final channelsAsync = ref.watch(_adminChannelsProvider);
    final rulesAsync = ref.watch(_adminBankRulesProvider);
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;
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
          const _AppSettingsCard(),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.rate_review_outlined),
              title: const Text('Phản hồi người dùng'),
              subtitle: const Text('Đánh giá và góp ý gửi từ ứng dụng'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const FeedbackInboxScreen()),
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text('Kênh chia sẻ liên kết kết bạn', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          channelsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => Text('Không tải được danh sách kênh: ${userMessage(err)}'),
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
                onPressed: offline ? null : () => _openBankRule(context, ref),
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
            error: (err, _) => Text('Không tải được cấu hình ngân hàng: ${userMessage(err)}'),
            data: (cached) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (offline || cached.fromCache)
                  OfflineDataNote(savedAt: cached.savedAt, actionsNeedingNetwork: 'Thêm, sửa, bật/tắt quy tắc'),
                if (cached.data.isEmpty)
                  const Text('Chưa có ngân hàng nào. Hứng mẫu thông báo thật rồi bấm Thêm.')
                else
                  Card(
                    child: Column(
                      children: [
                        for (final rule in cached.data)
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
                              onChanged: offline ? null : (value) => _toggleBankRule(context, ref, rule, value),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _BroadcastCard(offline: offline),
          const SizedBox(height: 16),
          _DemoShareRequestCard(offline: offline),
        ],
      ),
    );
  }
}

/// Tên, logo, màu chủ đạo đang áp dụng; bấm để sửa.
class _AppSettingsCard extends ConsumerWidget {
  const _AppSettingsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(currentAppSettingsProvider);
    return Card(
      child: ListTile(
        leading: const Icon(Icons.palette_outlined),
        title: const Text('Cài đặt ứng dụng'),
        subtitle: Text(settings.appName),
        trailing: CircleAvatar(radius: 12, backgroundColor: settings.seedColor),
        onTap: () => Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const AppSettingsFormScreen())),
      ),
    );
  }
}

/// Thông báo hệ thống: nháp, hẹn giờ, gửi (spec 2026-11-12). Mở màn quản lý riêng.
class _BroadcastCard extends StatelessWidget {
  const _BroadcastCard({required this.offline});

  final bool offline;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.notifications_active_outlined),
        title: const Text('Đẩy thông báo'),
        subtitle: const Text('Soạn nháp, hẹn giờ hoặc gửi ngay tới mọi người dùng'),
        trailing: FilledButton(
          // Theme đặt minimumSize rộng vô hạn → trong trailing sẽ ép title còn 1 ký tự/dòng.
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: offline
              ? null
              : () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const AnnouncementsScreen())),
          child: const Text('Mở'),
        ),
      ),
    );
  }
}

/// eKYC EK-03 chưa có tổ chức tín dụng thật: gửi yêu cầu xem hồ sơ thay "Công ty Tài chính Demo".
class _DemoShareRequestCard extends ConsumerWidget {
  const _DemoShareRequestCard({required this.offline});

  final bool offline;

  Future<void> _send(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final email = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Gửi yêu cầu xem hồ sơ thử'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.emailAddress,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Email người dùng', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Hủy')),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Gửi'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (email == null || email.isEmpty || !context.mounted) return;
    try {
      await ref.read(creditSharingServiceProvider).sendDemoRequest(email);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text('Đã gửi yêu cầu tới $email')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text('Không gửi được: ${userMessage(e)}')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.share_outlined),
        title: const Text('Yêu cầu xem hồ sơ thử'),
        subtitle: const Text('Gửi thay "Công ty Tài chính Demo" để thử luồng chia sẻ hồ sơ'),
        trailing: FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: offline ? null : () => _send(context, ref),
          child: const Text('Gửi'),
        ),
      ),
    );
  }
}
