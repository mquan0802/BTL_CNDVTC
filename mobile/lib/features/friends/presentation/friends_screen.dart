import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/expense_filter.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../core/widgets/tab_header.dart';
import '../../groups/presentation/my_groups_screen.dart' show avatarPalette;
import '../../profile/presentation/user_profile_notifier.dart';
import '../../share_channels/presentation/share_link_bottom_sheet.dart';
import '../data/friends_service.dart';

/// Danh sách bạn bè xếp A→Z theo tên đã bỏ dấu (Đ đứng cạnh D, không bị dồn cuối).
final _friendsProvider = FutureProvider.autoDispose<List<Friend>>(
  (ref) async {
    ref.refetchOnReconnect();
    final friends = await ref.watch(friendsServiceProvider).getFriends();
    return [...friends]..sort((a, b) => foldVietnamese(a.displayName).compareTo(foldVietnamese(b.displayName)));
  },
);

/// Tab "Bạn bè" ở thanh điều hướng dưới — trước là tab con trong màn Nhóm.
class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final myId = ref.watch(userProfileNotifierProvider).value?.id;

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TabHeader.text(
              'Bạn bè',
              actions: [
                TabHeaderAction(
                  icon: Icons.person_add_alt_1_rounded,
                  tooltip: 'Mời bạn bè',
                  onPressed: myId == null ? null : () => showShareLinkBottomSheet(context, link: friendShareLink(myId)),
                ),
              ],
            ),
            const Expanded(child: _FriendsTab()),
          ],
        ),
      ),
    );
  }
}

class _FriendsTab extends ConsumerWidget {
  const _FriendsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncValueView<List<Friend>>(
      value: ref.watch(_friendsProvider),
      onRetry: () => ref.invalidate(_friendsProvider),
      loading: (_) => ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: const [SkeletonListTile(), SkeletonListTile(), SkeletonListTile()],
      ),
      data: (friends) {
        if (friends.isEmpty) return const _NoFriends();
        return RefreshIndicator(
          onRefresh: () => ref.refresh(_friendsProvider.future),
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
            itemCount: friends.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) => _FriendCard(
              friend: friends[i],
              palette: avatarPalette[i % avatarPalette.length],
            ),
          ),
        );
      },
    );
  }
}

class _FriendCard extends StatelessWidget {
  const _FriendCard({required this.friend, required this.palette});

  final Friend friend;
  final (Color, Color) palette;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final since = friend.friendDate;
    final initialBox = Container(
      width: 48,
      height: 48,
      color: palette.$1,
      alignment: Alignment.center,
      child: Text(
        friend.displayName.isEmpty ? '?' : friend.displayName[0].toUpperCase(),
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: palette.$2),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: friend.avatarUrl == null
                ? initialBox
                : Image.network(
                    friend.avatarUrl!,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => initialBox,
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  friend.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: colorScheme.onSurface),
                ),
                if (since != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.handshake_outlined, size: 14, color: colorScheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text(
                        'Bạn bè từ ${formatDateForDisplay(since)}',
                        style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Chưa có bạn: thay chữ "Chưa có dữ liệu" chung chung bằng lời mời gửi link kết bạn.
class _NoFriends extends ConsumerWidget {
  const _NoFriends();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final myId = ref.watch(userProfileNotifierProvider).value?.id;

    return Center(
      // Cuộn được: xoay ngang thì bề cao không đủ chứa cả khối.
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: colorScheme.primaryContainer, shape: BoxShape.circle),
              child: Icon(Icons.people_alt_outlined, size: 34, color: colorScheme.onPrimaryContainer),
            ),
            const SizedBox(height: 16),
            Text(
              'Chưa có bạn bè nào',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: colorScheme.onSurface),
            ),
            const SizedBox(height: 6),
            Text(
              'Gửi liên kết kết bạn qua Zalo, Messenger hoặc tin nhắn để mọi người thêm bạn.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: myId == null ? null : () => showShareLinkBottomSheet(context, link: friendShareLink(myId)),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
              label: const Text('Mời bạn bè', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}
