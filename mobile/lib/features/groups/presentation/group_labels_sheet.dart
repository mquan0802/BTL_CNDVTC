import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../data/groups_service.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// 6 màu cho nhãn mới — lưu dạng '#RRGGBB' như API nhận.
const labelColors = ['#EF4444', '#F59E0B', '#10B981', '#3B82F6', '#8B5CF6', '#EC4899'];

/// '#RRGGBB' → Color; sai định dạng hoặc null (nhãn tạo từ nơi khác) → null để dùng màu trung tính.
Color? parseLabelColor(String? hex) {
  if (hex == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
  return Color(int.parse('FF${hex.substring(1)}', radix: 16));
}

final myLabelsProvider = FutureProvider.autoDispose<List<GroupLabel>>(
  (ref) => ref.watch(groupsServiceProvider).listLabels(),
);

/// Chip nhãn nhỏ trên thẻ nhóm / hàng lọc.
class GroupLabelChip extends StatelessWidget {
  const GroupLabelChip({super.key, required this.text, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color?.withValues(alpha: 0.15) ?? scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color ?? scheme.onSurfaceVariant),
      ),
    );
  }
}

/// Bảng nhãn của một nhóm: tick / bỏ tick rồi bấm **Lưu** mới gắn / gỡ (chỉ ảnh hưởng nhóm này).
/// Không xóa hẳn nhãn ở đây — việc đó ở [showManageLabelsSheet].
/// Lưu xong → đồng bộ lại danh sách nhóm (nhãn đi kèm danh sách, nên lọc được cả khi ngoại tuyến).
Future<void> showGroupLabelsSheet(BuildContext context, String groupId) => _showLabelsSheet(context, groupId);

/// Quản lý nhãn không gắn với nhóm nào: tạo / xóa hẳn nhãn (mở từ danh sách nhóm, form tạo nhóm).
Future<void> showManageLabelsSheet(BuildContext context) => _showLabelsSheet(context, null);

Future<void> _showLabelsSheet(BuildContext context, String? groupId) async {
  final engine = ProviderScope.containerOf(context).read(groupSyncEngineProvider);
  var changed = false;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _GroupLabelsSheet(groupId: groupId, onChanged: () => changed = true),
  );
  if (changed) await engine.syncMyGroups();
}

class _GroupLabelsSheet extends ConsumerStatefulWidget {
  const _GroupLabelsSheet({required this.groupId, required this.onChanged});

  /// null = chế độ quản lý: không có ô tick, có nút xóa hẳn nhãn.
  final String? groupId;
  final VoidCallback onChanged;

  @override
  ConsumerState<_GroupLabelsSheet> createState() => _GroupLabelsSheetState();
}

class _GroupLabelsSheetState extends ConsumerState<_GroupLabelsSheet> {
  final _title = TextEditingController();
  String _color = labelColors.first;
  String? _createError;
  bool _busy = false;

  /// Chế độ nhóm: nhãn đang gắn trên máy chủ ([_saved]) và lựa chọn chưa lưu ([_selected]).
  /// null cho tới khi danh sách nhóm trong kho nạp xong.
  Set<String>? _saved;
  Set<String>? _selected;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  GroupsService get _service => ref.read(groupsServiceProvider);

  void _showError(Object e) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(userMessage(e))));
  }

  void _toggle(String labelId) => setState(() {
        final s = _selected!;
        s.contains(labelId) ? s.remove(labelId) : s.add(labelId);
      });

  bool get _dirty => _selected != null && !setEquals(_selected, _saved);

  /// Gắn phần mới tick, gỡ phần vừa bỏ tick — chỉ trên nhóm này. Lỗi giữa chừng: giữ bảng, phần đã áp dụng vẫn ghi nhận.
  Future<void> _save() async {
    final groupId = widget.groupId!;
    final saved = _saved!;
    setState(() => _busy = true);
    try {
      for (final id in _selected!.difference(saved)) {
        await _service.addLabelToGroup(groupId, id);
        saved.add(id);
        widget.onChanged();
      }
      for (final id in saved.difference(_selected!)) {
        await _service.removeLabelFromGroup(groupId, id);
        saved.remove(id);
        widget.onChanged();
      }
      if (mounted) Navigator.of(context).pop();
    } on Object catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    setState(() => _busy = true);
    try {
      final label = await _service.createLabel(title, color: _color);
      if (!mounted) return;
      ref.invalidate(myLabelsProvider);
      _title.clear();
      _createError = null;
      _selected?.add(label.id); // chế độ nhóm: tick sẵn, bấm Lưu mới gắn
    } on Object catch (e) {
      // Trùng tên (409) hay sai độ dài: máy chủ trả câu tiếng Việt, hiện ngay dưới ô nhập.
      _createError = userMessage(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(GroupLabel label) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xóa hẳn nhãn "${label.title}"?'),
        content: const Text('Nhãn sẽ bị xóa và gỡ khỏi mọi nhóm đang gắn.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xóa')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.deleteLabel(label.id);
      widget.onChanged();
      if (mounted) ref.invalidate(myLabelsProvider);
    } on Object catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final offlineReason = switch (ref.watch(connectivityStateProvider)) {
      ConnectivityState.deviceOffline => 'Cần kết nối mạng để sửa nhãn',
      ConnectivityState.serverDown => 'Không kết nối được máy chủ. Vui lòng thử lại sau.',
      ConnectivityState.online => null,
    };
    final forGroup = widget.groupId != null;
    if (forGroup && _selected == null) {
      final groups = ref.watch(myGroupsProvider).value;
      if (groups != null) {
        final group = groups.where((g) => g.id == widget.groupId).firstOrNull;
        _saved = {for (final l in group?.labels ?? const <GroupLabel>[]) l.id};
        _selected = {..._saved!};
      }
    }
    final enabled = offlineReason == null && !_busy;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              title: Text(forGroup ? 'Nhãn của nhóm này' : 'Quản lý nhãn',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(forGroup
                  ? 'Tick để gắn, bỏ tick để gỡ khỏi nhóm này rồi bấm Lưu. Chỉ mình bạn thấy.'
                  : 'Tạo hoặc xóa hẳn nhãn — chỉ mình bạn thấy.'),
            ),
            if (offlineReason != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(offlineReason, style: TextStyle(color: scheme.error)),
              )
            else ...[
              ref.watch(myLabelsProvider).when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (e, _) => ListTile(
                      title: Text(userMessage(e)),
                      trailing: TextButton(
                        onPressed: () => ref.invalidate(myLabelsProvider),
                        child: const Text('Thử lại'),
                      ),
                    ),
                    data: (labels) => labels.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            child: Text('Chưa có nhãn nào. Tạo nhãn đầu tiên bên dưới.',
                                style: TextStyle(color: scheme.onSurfaceVariant)),
                          )
                        : Column(
                            children: [
                              for (final l in labels)
                                ListTile(
                                  key: Key('label-${l.id}'),
                                  enabled: enabled,
                                  leading: forGroup
                                      ? Checkbox(
                                          value: _selected?.contains(l.id) ?? false,
                                          onChanged: enabled && _selected != null ? (_) => _toggle(l.id) : null,
                                        )
                                      : null,
                                  title: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 6,
                                        backgroundColor: parseLabelColor(l.color) ?? scheme.outline,
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(child: Text(l.title, overflow: TextOverflow.ellipsis)),
                                    ],
                                  ),
                                  trailing: forGroup
                                      ? null
                                      : IconButton(
                                          tooltip: 'Xóa hẳn nhãn',
                                          icon: const Icon(Icons.delete_outline_rounded),
                                          onPressed: enabled ? () => _delete(l) : null,
                                        ),
                                  onTap: forGroup && _selected != null ? () => _toggle(l.id) : null,
                                ),
                            ],
                          ),
                  ),
              const Divider(height: 24),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const Key('new-label-title'),
                      controller: _title,
                      enabled: enabled,
                      maxLength: 50,
                      decoration: InputDecoration(
                        labelText: 'Tạo nhãn mới',
                        hintText: 'Ví dụ: Du lịch, Phòng trọ',
                        errorText: _createError,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() => _createError = null),
                      onSubmitted: (_) => _create(),
                    ),
                    Row(
                      children: [
                        for (final c in labelColors)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: InkWell(
                              key: Key('label-color-$c'),
                              customBorder: const CircleBorder(),
                              onTap: enabled ? () => setState(() => _color = c) : null,
                              child: CircleAvatar(
                                radius: 14,
                                backgroundColor: parseLabelColor(c),
                                child: c == _color ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton(
                        onPressed: enabled && _title.text.trim().isNotEmpty ? _create : null,
                        child: const Text('Tạo nhãn'),
                      ),
                    ),
                  ],
                ),
              ),
              if (forGroup)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: FilledButton(
                    key: const Key('save-labels'),
                    onPressed: enabled && _dirty ? _save : null,
                    child: const Text('Lưu'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
