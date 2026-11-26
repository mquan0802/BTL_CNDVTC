import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/error/app_failure.dart';
import '../data/groups_service.dart';
import 'group_labels_sheet.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Mở form tạo nhóm dạng bottom sheet nửa màn hình (kéo lên để xem hết nếu
/// bàn phím che). Trả về [GroupDetail] của nhóm vừa tạo, hoặc null nếu người
/// dùng đóng form mà không tạo.
Future<GroupDetail?> showCreateGroupSheet(BuildContext context) {
  return showModalBottomSheet<GroupDetail>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _CreateGroupSheet(),
  );
}

class _CreateGroupSheet extends ConsumerStatefulWidget {
  const _CreateGroupSheet();

  @override
  ConsumerState<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends ConsumerState<_CreateGroupSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  /// "Loại nhóm" = nhãn cá nhân gắn ngay sau khi tạo; null = không gắn.
  String? _labelId;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    try {
      final service = ref.read(groupsServiceProvider);
      final detail = await service.createGroup(_nameController.text.trim());
      final labelId = _labelId;
      if (labelId != null) {
        // Nhóm đã tạo xong — gắn nhãn hỏng thì vẫn vào nhóm, chỉ báo để gắn lại sau.
        try {
          await service.addLabelToGroup(detail.id, labelId);
        } on Object {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBarNow(
              const SnackBar(content: Text('Đã tạo nhóm nhưng chưa gắn được nhãn, hãy gắn lại trong Cài đặt nhóm')),
            );
          }
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop(detail);
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBarNow(
        SnackBar(content: Text(AppFailure.fromDio(e).message ?? 'Không tạo được nhóm')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// Chọn "loại nhóm" từ nhãn của mình; chưa có nhãn hợp ý thì tạo ngay tại đây.
  Widget _labelPicker() {
    final labels = ref.watch(myLabelsProvider);
    final items = labels.value ?? const <GroupLabel>[];
    // Nhãn vừa bị xóa trong bảng quản lý → về "Không gắn nhãn".
    final value = items.any((l) => l.id == _labelId) ? _labelId : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String?>(
          key: ValueKey(value),
          initialValue: value,
          isExpanded: true, // mục có Flexible (tên nhãn dài) cần bề ngang hữu hạn
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            helperText: labels.isLoading
                ? 'Đang tải nhãn…'
                : labels.hasError
                    ? 'Không tải được nhãn — vẫn tạo nhóm được'
                    : 'Là nhãn riêng của bạn, dùng để lọc nhóm',
          ),
          items: [
            const DropdownMenuItem(value: null, child: Text('Không gắn nhãn')),
            for (final l in items)
              DropdownMenuItem(
                value: l.id,
                child: Row(children: [
                  CircleAvatar(
                    radius: 6,
                    backgroundColor: parseLabelColor(l.color) ?? Theme.of(context).colorScheme.outline,
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: Text(l.title, overflow: TextOverflow.ellipsis)),
                ]),
              ),
          ],
          onChanged: (v) => setState(() => _labelId = v),
        ),
        TextButton.icon(
          onPressed: () => showManageLabelsSheet(context),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Tạo nhãn mới'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final color = brand.fill;
    final name = _nameController.text.trim();

    return SafeArea(
      child: DraggableScrollableSheet(
        initialChildSize: 0.55,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        expand: false,
        builder: (context, scrollController) => Form(
          key: _formKey,
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text('Tạo nhóm', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 20),
              Center(
                child: CircleAvatar(
                  radius: 32,
                  backgroundColor: color,
                  // Chưa gõ tên: icon nhóm thay cho dấu "?" khó hiểu; gõ rồi thì xem trước chữ cái đầu.
                  child: name.isEmpty
                      ? Icon(Icons.groups_rounded, size: 32, color: brand.onFill)
                      : Text(
                          name[0].toUpperCase(),
                          style: TextStyle(
                            fontSize: 26,
                            color: brand.onFill,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 24),
              const Text('Tên nhóm', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              TextFormField(
                controller: _nameController,
                maxLength: 150,
                decoration: const InputDecoration(hintText: 'VD: Du lịch Đà Lạt'),
                onChanged: (_) => setState(() {}),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return 'Nhập tên nhóm';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              const Text('Loại nhóm', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              _labelPicker(),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _isSubmitting ? null : _submit,
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        // Nút đang khóa (nền xám): vòng xoay giữ màu chủ đạo mặc định cho dễ thấy.
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Tạo nhóm'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
