import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../data/groups_service.dart';
import 'add_member_sheet.dart';
import 'invite_management_sheet.dart';

void showGroupSettingsSheet(BuildContext context, GroupDetail group, {required VoidCallback onGroupChanged}) {
  showModalBottomSheet<void>(
    context: context,
    builder: (_) => _GroupSettingsSheet(group: group, onGroupChanged: onGroupChanged),
  );
}

class _GroupSettingsSheet extends ConsumerStatefulWidget {
  const _GroupSettingsSheet({required this.group, required this.onGroupChanged});

  final GroupDetail group;
  final VoidCallback onGroupChanged;

  @override
  ConsumerState<_GroupSettingsSheet> createState() => _GroupSettingsSheetState();
}

class _GroupSettingsSheetState extends ConsumerState<_GroupSettingsSheet> {
  late bool _requiresApproval = widget.group.requiresJoinApproval;
  bool _saving = false;

  Future<void> _toggleApproval(bool value) async {
    final previous = _requiresApproval;
    setState(() {
      _requiresApproval = value;
      _saving = true;
    });
    try {
      await ref
          .read(groupsServiceProvider)
          .updateSettings(widget.group.id, joinApproval: value ? 'REQUIRED' : 'AUTO');
    } on Object catch (e) {
      if (mounted) {
        setState(() => _requiresApproval = previous);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppFailure.fromDio(e).message ?? 'Không lưu được cấu hình')),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    widget.onGroupChanged();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.fact_check_outlined),
            title: const Text('Cần duyệt yêu cầu vào nhóm'),
            subtitle: const Text('Áp dụng cho cả link nhóm và mã QR'),
            value: _requiresApproval,
            onChanged: _saving ? null : _toggleApproval,
          ),
          ListTile(
            leading: const Icon(Icons.person_add_alt_rounded),
            title: const Text('Thêm thành viên'),
            subtitle: const Text('Thêm thẳng từ danh sách bạn bè'),
            onTap: () {
              Navigator.of(context).pop();
              showAddMemberSheet(
                context,
                groupId: widget.group.id,
                memberUserIds: widget.group.members.map((m) => m.userId).toSet(),
                onMemberAdded: widget.onGroupChanged,
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.link_rounded),
            title: const Text('Link nhóm'),
            subtitle: const Text('Chia sẻ liên kết hoặc mã QR'),
            onTap: () {
              Navigator.of(context).pop();
              showInviteManagementSheet(context, groupId: widget.group.id);
            },
          ),
          // >>> Các mục cấu hình nhóm khác thêm vào đây <<<
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
