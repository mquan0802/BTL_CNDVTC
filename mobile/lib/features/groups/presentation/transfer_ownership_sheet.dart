import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../data/groups_service.dart';
import '../../../core/widgets/snack_bar_now.dart';

Future<void> showTransferOwnershipSheet(
  BuildContext context, {
  required GroupDetail group,
  required VoidCallback onTransferred,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _TransferOwnershipSheet(group: group, onTransferred: onTransferred),
  );
}

class _TransferOwnershipSheet extends ConsumerStatefulWidget {
  const _TransferOwnershipSheet({required this.group, required this.onTransferred});

  final GroupDetail group;
  final VoidCallback onTransferred;

  @override
  ConsumerState<_TransferOwnershipSheet> createState() => _TransferOwnershipSheetState();
}

class _TransferOwnershipSheetState extends ConsumerState<_TransferOwnershipSheet> {
  String _query = '';
  String? _selectedMemberId;
  bool _transferring = false;

  Future<void> _confirmAndTransfer(GroupMember member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _TransferConfirmationDialog(memberName: member.displayName),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _transferring = true);
    try {
      await ref.read(groupsServiceProvider).transferOwnership(widget.group.id, member.id);
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(
          SnackBar(content: Text(AppFailure.fromDio(e).message ?? 'Không chuyển được quyền trưởng nhóm')),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _transferring = false);
    }

    if (mounted) {
      Navigator.of(context).pop();
      widget.onTransferred();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final others = widget.group.members.where((m) => m.role != 'OWNER').toList();
    final query = _query.trim().toLowerCase();
    final filtered = query.isEmpty
        ? others
        : others.where((m) => m.displayName.toLowerCase().contains(query)).toList();
    final selectedMatches = filtered.where((m) => m.id == _selectedMemberId);
    final selected = selectedMatches.isEmpty ? null : selectedMatches.first;

    return SafeArea(
      child: DraggableScrollableSheet(
        initialChildSize: 0.75,
        maxChildSize: 0.92,
        minChildSize: 0.5,
        expand: false,
        builder: (context, scrollController) => Column(
          children: [
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text('Chuyển quyền trưởng nhóm', style: Theme.of(context).textTheme.titleLarge),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'BƯỚC 1/2',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text('Chọn thành viên sẽ trở thành trưởng nhóm mới. Sau khi chuyển, quyền hạn quản lý nhóm sẽ thuộc về người này.'),
                  const SizedBox(height: 16),
                  TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: 'Tìm theo tên...',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  const SizedBox(height: 16),
                  if (others.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('Nhóm chưa có thành viên nào khác để chuyển quyền'),
                    )
                  else ...[
                    Text(
                      'THÀNH VIÊN (${filtered.length})',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    for (final member in filtered)
                      _MemberOptionTile(
                        member: member,
                        selected: member.id == _selectedMemberId,
                        onTap: () => setState(() => _selectedMemberId = member.id),
                      ),
                  ],
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: selected == null || _transferring ? null : () => _confirmAndTransfer(selected),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Tiếp tục chuyển quyền'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemberOptionTile extends StatelessWidget {
  const _MemberOptionTile({required this.member, required this.selected, required this.onTap});

  final GroupMember member;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: selected ? colorScheme.primaryContainer.withValues(alpha: 0.4) : null,
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          child: Text(member.displayName.isEmpty ? '?' : member.displayName[0].toUpperCase()),
        ),
        title: Text(member.displayName),
        subtitle: Text('Tham gia từ ${formatDateForDisplay(member.joinedAt)}'),
        trailing: Icon(
          selected ? Icons.check_circle_rounded : Icons.radio_button_off_rounded,
          color: selected ? colorScheme.primary : colorScheme.outline,
        ),
      ),
    );
  }
}

class _TransferConfirmationDialog extends StatelessWidget {
  const _TransferConfirmationDialog({required this.memberName});

  final String memberName;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: Colors.orange.shade100, borderRadius: BorderRadius.circular(20)),
            child: Text(
              'XÁC NHẬN QUAN TRỌNG',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.orange.shade900),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.shield_outlined, color: colorScheme.primary),
              const SizedBox(width: 8),
              const Expanded(child: Text('Chuyển quyền trưởng nhóm?')),
            ],
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$memberName sẽ trở thành trưởng nhóm mới, bạn sẽ trở thành thành viên thường.'),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.errorContainer.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, size: 18, color: colorScheme.error),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Bạn sẽ mất quyền duyệt thành viên, lưu trữ nhóm và chỉnh sửa thông tin nhóm.',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Chuyển quyền'),
              ),
            ),
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Hủy')),
          ],
        ),
      ],
    );
  }
}
