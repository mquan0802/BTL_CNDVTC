import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../data/announcements_api.dart';
import 'announcement_compose_screen.dart';

final announcementsProvider = FutureProvider.autoDispose.family<List<Announcement>, AnnouncementStatus>(
  (ref, status) => ref.watch(announcementsApiProvider).list(status),
);

/// Thông báo hệ thống (spec 2026-11-12 Mục 8): ba tab Nháp / Đã hẹn / Đã gửi.
class AnnouncementsScreen extends ConsumerWidget {
  const AnnouncementsScreen({super.key});

  Future<void> _open(BuildContext context, WidgetRef ref, Announcement? a) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AnnouncementComposeScreen(announcement: a)),
    );
    // Một thao tác có thể chuyển thông báo giữa các tab — tải lại cả ba.
    if (changed == true) {
      for (final s in AnnouncementStatus.values) {
        ref.invalidate(announcementsProvider(s));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: AnnouncementStatus.values.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Thông báo hệ thống'),
          bottom: TabBar(tabs: [for (final s in AnnouncementStatus.values) Tab(text: s.label)]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _open(context, ref, null),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Soạn mới'),
        ),
        body: TabBarView(
          children: [
            for (final s in AnnouncementStatus.values) _AnnouncementList(status: s, onOpen: (a) => _open(context, ref, a)),
          ],
        ),
      ),
    );
  }
}

class _AnnouncementList extends ConsumerWidget {
  const _AnnouncementList({required this.status, required this.onOpen});

  final AnnouncementStatus status;
  final ValueChanged<Announcement> onOpen;

  String _meta(Announcement a) => switch (a.status) {
        AnnouncementStatus.draft => 'Sửa lúc ${formatDateTimeForDisplay(a.updatedAt.toLocal())}',
        AnnouncementStatus.scheduled => 'Gửi lúc ${formatDateTimeForDisplay(a.sendAt!.toLocal())}',
        AnnouncementStatus.sent =>
          'Đã gửi lúc ${formatDateTimeForDisplay(a.sentAt!.toLocal())} · ${sentSummary(a, DateTime.now())}',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = announcementsProvider(status);
    return AsyncValueView<List<Announcement>>(
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      data: (items) {
        if (items.isEmpty) {
          return const EmptyStateView(message: 'Chưa có thông báo nào', icon: Icons.campaign_outlined);
        }
        return RefreshIndicator(
          onRefresh: () => ref.refresh(provider.future),
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 88), // chừa chỗ cho nút "Soạn mới"
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final a = items[index];
              return ListTile(
                title: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${a.body}\n${_meta(a)}', maxLines: 2, overflow: TextOverflow.ellipsis),
                isThreeLine: true,
                onTap: () => onOpen(a),
              );
            },
          ),
        );
      },
    );
  }
}
