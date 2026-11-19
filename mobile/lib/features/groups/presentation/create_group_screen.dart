import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/error/app_failure.dart';
import '../data/groups_service.dart';

/// Loại nhóm — chưa có API, chỉ hiện cho đúng UI mockup.
/// ponytail: fix cứng vì backend chưa có bảng nhãn nhóm; bỏ hardcode khi có.
const _groupTypes = ['Du lịch', 'Ăn uống', 'Sinh hoạt', 'Dã ngoại', 'Khác'];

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

  String _groupType = _groupTypes.first;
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
      final detail = await ref.read(groupsServiceProvider).createGroup(_nameController.text.trim());
      if (!mounted) return;
      Navigator.of(context).pop(detail);
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppFailure.fromDio(e).message ?? 'Không tạo được nhóm')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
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
              DropdownButtonFormField<String>(
                initialValue: _groupType,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: [
                  for (final type in _groupTypes) DropdownMenuItem(value: type, child: Text(type)),
                ],
                onChanged: (value) => setState(() => _groupType = value ?? _groupType),
              ),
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
