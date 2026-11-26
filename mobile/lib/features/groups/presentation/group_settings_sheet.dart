import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../expenses/presentation/expense_categories_sheet.dart';
import '../../recurring/presentation/recurring_rules_screen.dart';
import '../data/groups_service.dart';
import 'add_member_sheet.dart';
import 'group_labels_sheet.dart';
import 'invite_management_sheet.dart';
import 'transfer_ownership_sheet.dart';
import '../../../core/widgets/snack_bar_now.dart';

void showGroupSettingsSheet(
  BuildContext context,
  GroupDetail group, {
  required VoidCallback onGroupChanged,
  required VoidCallback onGroupLeft,
}) {
  showModalBottomSheet<void>(
    context: context,
    // Cao theo nội dung thay vì tối đa 9/16 màn — màn thấp (hoặc có dải Ngoại tuyến) vẫn thấy đủ mục, thiếu chỗ thì cuộn.
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _GroupSettingsSheet(group: group, onGroupChanged: onGroupChanged, onGroupLeft: onGroupLeft),
  );
}

class _GroupSettingsSheet extends ConsumerStatefulWidget {
  const _GroupSettingsSheet({required this.group, required this.onGroupChanged, required this.onGroupLeft});

  final GroupDetail group;
  final VoidCallback onGroupChanged;
  final VoidCallback onGroupLeft;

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
      await ref.read(groupsServiceProvider).updateSettings(widget.group.id, joinApproval: value ? 'REQUIRED' : 'AUTO');
    } on Object catch (e) {
      if (mounted) {
        setState(() => _requiresApproval = previous);
        ScaffoldMessenger.of(context).showSnackBarNow(
          SnackBar(content: Text(AppFailure.fromDio(e).message ?? 'Không lưu được cấu hình')),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    widget.onGroupChanged();
  }

  Future<void> _leaveGroup() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rời nhóm?'),
        content: const Text('Bạn sẽ không còn xem được nhóm này nữa.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Rời nhóm')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    if (widget.group.isOwner && widget.group.members.length > 1) {
      ScaffoldMessenger.of(context).showSnackBarNow(
        const SnackBar(content: Text('Hãy chuyển quyền trưởng nhóm cho người khác trước khi rời nhóm')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(groupsServiceProvider).leaveGroup(widget.group.id);
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(
          SnackBar(content: Text(AppFailure.fromDio(e).message ?? 'Không rời được nhóm')),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }

    if (mounted) {
      Navigator.of(context).pop();
      widget.onGroupLeft();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOwner = widget.group.isOwner;
    // QT-25: mời/thêm thành viên, chuyển quyền, rời nhóm, đổi cấu hình đều phụ thuộc trạng thái
    // toàn nhóm tại thời điểm thực — khóa sẵn khi không kết nối được, không vào hàng đợi.
    final offlineReason = switch (ref.watch(connectivityStateProvider)) {
      ConnectivityState.deviceOffline => 'Cần có mạng để quản lý nhóm',
      ConnectivityState.serverDown => 'Không kết nối được máy chủ. Vui lòng thử lại sau.',
      ConnectivityState.online => null,
    };
    final canManage = offlineReason == null;

    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (offlineReason != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Text(offlineReason, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            if (isOwner)
              SwitchListTile(
                secondary: const Icon(Icons.fact_check_outlined),
                title: const Text('Cần duyệt yêu cầu vào nhóm'),
                subtitle: const Text('Áp dụng cho cả link nhóm và mã QR'),
                value: _requiresApproval,
                onChanged: _saving || !canManage ? null : _toggleApproval,
              ),
            if (isOwner)
              ListTile(
                leading: const Icon(Icons.person_add_alt_rounded),
                enabled: canManage,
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
              enabled: canManage,
              title: const Text('Link nhóm'),
              subtitle: const Text('Chia sẻ liên kết hoặc mã QR'),
              onTap: () {
                Navigator.of(context).pop();
                showInviteManagementSheet(context, groupId: widget.group.id, isOwner: isOwner);
              },
            ),
            ListTile(
              leading: const Icon(Icons.label_outline_rounded),
              enabled: canManage,
              title: const Text('Nhãn của bạn'),
              subtitle: const Text('Phân loại nhóm — chỉ mình bạn thấy'),
              onTap: () {
                Navigator.of(context).pop();
                showGroupLabelsSheet(context, widget.group.id);
              },
            ),
            if (isOwner)
              ListTile(
                leading: const Icon(Icons.sell_outlined),
                enabled: canManage,
                title: const Text('Danh mục khoản chi'),
                subtitle: const Text('Phân loại khoản chi của nhóm'),
                onTap: () {
                  Navigator.of(context).pop();
                  showExpenseCategoriesSheet(context, widget.group.id);
                },
              ),
            ListTile(
              leading: const Icon(Icons.event_repeat_rounded),
              title: const Text('Lịch định kỳ'),
              subtitle: Text(isOwner ? 'Tự tạo khoản chi, tự nhắc nợ theo lịch' : 'Xem các lịch của nhóm'),
              onTap: () {
                final navigator = Navigator.of(context);
                navigator.pop();
                navigator.push(MaterialPageRoute<void>(builder: (_) => RecurringRulesScreen(group: widget.group)));
              },
            ),
            if (isOwner)
              ListTile(
                leading: const Icon(Icons.swap_horiz_rounded),
                enabled: canManage,
                title: const Text('Chuyển quyền trưởng nhóm'),
                onTap: () {
                  Navigator.of(context).pop();
                  showTransferOwnershipSheet(context, group: widget.group, onTransferred: widget.onGroupChanged);
                },
              ),
            ListTile(
              leading: Icon(Icons.logout_rounded, color: Theme.of(context).colorScheme.error),
              title: Text('Rời nhóm', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              enabled: canManage,
              onTap: _saving ? null : _leaveGroup,
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
