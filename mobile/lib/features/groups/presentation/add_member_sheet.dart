import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../friends/data/friends_service.dart';
import '../data/groups_service.dart';
import '../../../core/widgets/snack_bar_now.dart';

Future<void> showAddMemberSheet(
  BuildContext context, {
  required String groupId,
  required Set<String> memberUserIds,
  required VoidCallback onMemberAdded,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AddMemberSheet(groupId: groupId, memberUserIds: memberUserIds, onMemberAdded: onMemberAdded),
  );
}

final _friendsProvider = FutureProvider.autoDispose<List<Friend>>(
  (ref) {
    ref.refetchOnReconnect();
    return ref.watch(friendsServiceProvider).getFriends();
  },
);

class _AddMemberSheet extends ConsumerStatefulWidget {
  const _AddMemberSheet({required this.groupId, required this.memberUserIds, required this.onMemberAdded});

  final String groupId;
  final Set<String> memberUserIds;
  final VoidCallback onMemberAdded;

  @override
  ConsumerState<_AddMemberSheet> createState() => _AddMemberSheetState();
}

class _AddMemberSheetState extends ConsumerState<_AddMemberSheet> {
  final _adding = <String>{};
  final _added = <String>{};

  Future<void> _add(Friend friend) async {
    setState(() => _adding.add(friend.id));
    try {
      await ref.read(groupsServiceProvider).addMember(widget.groupId, friend.id);
      if (mounted) setState(() => _added.add(friend.id));
      widget.onMemberAdded();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(
          SnackBar(content: Text(AppFailure.fromDio(e).message ?? 'Không thêm được thành viên')),
        );
      }
    } finally {
      if (mounted) setState(() => _adding.remove(friend.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final friendsAsync = ref.watch(_friendsProvider);

    return SafeArea(
      child: DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        minChildSize: 0.4,
        expand: false,
        builder: (context, scrollController) => friendsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Text(AppFailure.fromDio(err).message ?? 'Không tải được danh sách bạn bè'),
          ),
          data: (friends) {
            final invitable = friends.where((f) => !widget.memberUserIds.contains(f.id)).toList();

            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              children: [
                Text('Thêm thành viên', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                if (invitable.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('Mọi bạn bè của bạn đã ở trong nhóm này'),
                  )
                else
                  for (final friend in invitable)
                    ListTile(
                      leading: CircleAvatar(
                        backgroundImage: friend.avatarUrl != null ? NetworkImage(friend.avatarUrl!) : null,
                        child: friend.avatarUrl == null
                            ? Text(friend.displayName.isEmpty ? '?' : friend.displayName[0].toUpperCase())
                            : null,
                      ),
                      title: Text(friend.displayName),
                      trailing: _added.contains(friend.id)
                          ? Icon(Icons.check_circle_rounded, color: Theme.of(context).colorScheme.primary)
                          : _adding.contains(friend.id)
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : TextButton(onPressed: () => _add(friend), child: const Text('Thêm')),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }
}
