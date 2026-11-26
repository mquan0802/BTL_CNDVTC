import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../data/groups_service.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Toàn bộ thành viên nhóm; trưởng nhóm xoá được thành viên khác (chỉ khi người đó đã hết nợ — server kiểm).
Future<void> showGroupMembersSheet(BuildContext context, GroupDetail group) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _GroupMembersSheet(initial: group),
  );
}

class _GroupMembersSheet extends ConsumerStatefulWidget {
  const _GroupMembersSheet({required this.initial});

  final GroupDetail initial;

  @override
  ConsumerState<_GroupMembersSheet> createState() => _GroupMembersSheetState();
}

class _GroupMembersSheetState extends ConsumerState<_GroupMembersSheet> {
  final _busy = <String>{};

  Future<void> _remove(GroupDetail group, GroupMember member) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Xoá ${member.displayName} khỏi nhóm?'),
        content:
            const Text('Người này sẽ không xem và ghi khoản chi trong nhóm nữa. Lịch sử khoản chi cũ vẫn giữ nguyên.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Xoá')),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy.add(member.id));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(groupsServiceProvider).removeMember(group.id, member.id);
      messenger.showSnackBarNow(SnackBar(content: Text('Đã xoá ${member.displayName} khỏi nhóm')));
    } catch (error) {
      messenger.showSnackBarNow(SnackBar(content: Text(_removeErrorMessage(error, member))));
    } finally {
      // Kéo lại nhóm: danh sách ở đây và hàng thành viên đầu màn nhóm cùng đọc từ kho trên máy.
      ref.read(groupSyncEngineProvider).refresh(group.id, force: true);
      if (mounted) setState(() => _busy.remove(member.id));
    }
  }

  static String _removeErrorMessage(Object error, GroupMember member) {
    final inner = error is DioException ? error.error : null;
    // Câu của server kèm số dư thô ("-50000") — thay bằng câu dễ hiểu.
    if (inner is ApiException && inner.errorCode == 'MEMBER_NON_ZERO_BALANCE') {
      return '${member.displayName} còn công nợ trong nhóm — thanh toán xong mới xoá được';
    }
    return userMessage(error);
  }

  @override
  Widget build(BuildContext context) {
    final group = ref.watch(groupDetailProvider(widget.initial.id)).value ?? widget.initial;
    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    final online = ref.watch(connectivityStateProvider) == ConnectivityState.online;
    final canRemove = group.isOwner && group.status != 'ARCHIVED';
    final scheme = Theme.of(context).colorScheme;

    // Trưởng nhóm lên đầu, còn lại theo thứ tự vào nhóm.
    final members = [...group.members]..sort((a, b) {
        if (a.role != b.role) return a.role == 'OWNER' ? -1 : 1;
        return a.joinedAt.compareTo(b.joinedAt);
      });

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text('Thành viên (${members.length})', style: Theme.of(context).textTheme.titleLarge),
        ),
        if (canRemove && !online)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Text('Cần có mạng để xoá thành viên', style: TextStyle(color: scheme.error)),
          ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              for (final m in members)
                ListTile(
                  key: ValueKey('member-${m.id}'),
                  leading: CircleAvatar(
                    backgroundImage: m.avatarUrl == null ? null : NetworkImage(m.avatarUrl!),
                    child: m.avatarUrl == null && m.displayName.isNotEmpty
                        ? Text(m.displayName.characters.first.toUpperCase())
                        : null,
                  ),
                  title: Text(m.userId == myUserId ? '${m.displayName} (Bạn)' : m.displayName),
                  subtitle: Text(
                    '${m.role == 'OWNER' ? 'Trưởng nhóm · ' : ''}Tham gia ${formatDateForDisplay(m.joinedAt.toLocal())}',
                  ),
                  trailing: !canRemove || m.role == 'OWNER'
                      ? null
                      : _busy.contains(m.id)
                          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                          : IconButton(
                              tooltip: 'Xoá khỏi nhóm',
                              icon: Icon(Icons.person_remove_outlined, color: online ? scheme.error : null),
                              onPressed: online ? () => _remove(group, m) : null,
                            ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
