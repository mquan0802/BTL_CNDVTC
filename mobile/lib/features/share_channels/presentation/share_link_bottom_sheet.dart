import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/offline/cache/network_status.dart';
import '../data/share_channels_service.dart';
import '../../../core/widgets/snack_bar_now.dart';

Future<bool> _launchExternal(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

Future<void> _systemShare(String text) async {
  await SharePlus.instance.share(ShareParams(text: text));
}

/// Bảng chọn kênh chia sẻ — danh sách và cách mở từng kênh do admin cấu hình
/// (Mục 7.2, 7.10). Hai tham số override chỉ để test thay thế tác dụng phụ.
Future<void> showShareLinkBottomSheet(
  BuildContext context, {
  required String link,
  Future<bool> Function(Uri uri)? launchUrlOverride,
  Future<void> Function(String text)? systemShareOverride,
}) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (_) => _ShareLinkSheet(
      link: link,
      launch: launchUrlOverride ?? _launchExternal,
      systemShare: systemShareOverride ?? _systemShare,
    ),
  );
}

final _enabledChannelsProvider = FutureProvider.autoDispose<List<ShareChannel>>(
  (ref) {
    ref.refetchOnReconnect();
    return ref.watch(shareChannelsServiceProvider).getEnabled();
  },
);

class _ShareLinkSheet extends ConsumerWidget {
  const _ShareLinkSheet({required this.link, required this.launch, required this.systemShare});

  final String link;
  final Future<bool> Function(Uri uri) launch;
  final Future<void> Function(String text) systemShare;

  Future<void> _share(BuildContext context, ShareChannel channel) async {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();

    if (channel.launchType == 'copy_then_open') {
      await Clipboard.setData(ClipboardData(text: link));
      messenger.showSnackBarNow(
        SnackBar(content: Text('Đã sao chép liên kết — dán vào ${channel.label}')),
      );
    }

    final uri = channel.launchType == 'system_share' ? null : channel.buildUri(link);
    final opened = uri != null && await launch(uri).catchError((_) => false);
    if (!opened) await systemShare(link);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final channelsAsync = ref.watch(_enabledChannelsProvider);
    Widget systemShareTile({Widget? subtitle}) => ListTile(
          leading: const Icon(Icons.ios_share_rounded),
          title: const Text('Chia sẻ bằng ứng dụng khác'),
          subtitle: subtitle,
          onTap: () {
            Navigator.of(context).pop();
            systemShare(link);
          },
        );

    return SafeArea(
      child: channelsAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => systemShareTile(subtitle: const Text('Không tải được danh sách kênh')),
        // Cuộn được: bottom sheet cao tối đa ~9/16 màn hình, xoay ngang là không đủ chỗ cho mọi kênh.
        data: (channels) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Chia sẻ liên kết kết bạn', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              for (final channel in channels)
                ListTile(
                  leading: _ChannelIcon(url: channel.iconUrl),
                  title: Text(channel.label),
                  onTap: () => _share(context, channel),
                ),
              // Admin tắt hết kênh (hoặc không bật kênh share sheet) thì bảng vẫn có lối chia sẻ.
              if (!channels.any((c) => c.launchType == 'system_share')) systemShareTile(),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChannelIcon extends StatelessWidget {
  const _ChannelIcon({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    const fallback = Icon(Icons.share_rounded);
    final iconUrl = url;
    if (iconUrl == null || iconUrl.isEmpty) return fallback;
    return Image.network(iconUrl, width: 28, height: 28, errorBuilder: (_, __, ___) => fallback);
  }
}
