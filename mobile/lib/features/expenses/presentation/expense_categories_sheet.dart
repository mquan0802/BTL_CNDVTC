import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/offline/cache/network_status.dart';
import '../data/expense_categories_service.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Trưởng nhóm quản lý danh mục khoản chi của nhóm: thêm, đổi tên, xóa. Cần có mạng.
Future<void> showExpenseCategoriesSheet(BuildContext context, String groupId) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ExpenseCategoriesSheet(groupId: groupId),
    );

class ExpenseCategoriesSheet extends ConsumerStatefulWidget {
  const ExpenseCategoriesSheet({required this.groupId, super.key});

  final String groupId;

  @override
  ConsumerState<ExpenseCategoriesSheet> createState() => _ExpenseCategoriesSheetState();
}

class _ExpenseCategoriesSheetState extends ConsumerState<ExpenseCategoriesSheet> {
  final _name = TextEditingController();
  String? _createError;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  ExpenseCategoriesService get _service => ref.read(expenseCategoriesServiceProvider);

  /// Chạy một thao tác ghi rồi tải lại danh sách; lỗi (trùng tên, mất quyền…) báo bằng câu của máy chủ.
  Future<bool> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) ref.invalidate(groupCategoriesProvider(widget.groupId));
      return true;
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(userMessage(e))));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() => _busy = true);
    try {
      await _service.create(widget.groupId, name);
      if (!mounted) return;
      ref.invalidate(groupCategoriesProvider(widget.groupId));
      _name.clear();
      _createError = null;
    } on Object catch (e) {
      _createError = userMessage(e); // trùng tên (409): hiện ngay dưới ô nhập
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rename(ExpenseCategory category) async {
    final controller = TextEditingController(text: category.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đổi tên danh mục'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 50,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('Lưu')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty || name == category.name || !mounted) return;
    await _run(() => _service.rename(widget.groupId, category.id, name));
  }

  Future<void> _delete(ExpenseCategory category) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xóa danh mục "${category.name}"?'),
        content: const Text('Các khoản chi đang thuộc danh mục này sẽ chuyển về "Không có danh mục".'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xóa')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() => _service.delete(widget.groupId, category.id));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final offlineReason = switch (ref.watch(connectivityStateProvider)) {
      ConnectivityState.deviceOffline => 'Cần kết nối mạng để sửa danh mục',
      ConnectivityState.serverDown => 'Không kết nối được máy chủ. Vui lòng thử lại sau.',
      ConnectivityState.online => null,
    };
    final enabled = offlineReason == null && !_busy;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ListTile(
              title: Text('Danh mục khoản chi', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('Thành viên chọn danh mục khi ghi khoản chi (không bắt buộc).'),
            ),
            if (offlineReason != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(offlineReason, style: TextStyle(color: scheme.error)),
              ),
            ref.watch(groupCategoriesProvider(widget.groupId)).when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (e, _) => ListTile(
                    title: Text(userMessage(e)),
                    trailing: TextButton(
                      onPressed: () => ref.invalidate(groupCategoriesProvider(widget.groupId)),
                      child: const Text('Thử lại'),
                    ),
                  ),
                  data: (items) => items.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: Text('Chưa có danh mục nào. Thêm danh mục đầu tiên bên dưới.',
                              style: TextStyle(color: scheme.onSurfaceVariant)),
                        )
                      : Column(
                          children: [
                            for (final c in items)
                              ListTile(
                                key: Key('category-${c.id}'),
                                enabled: enabled,
                                leading: const Icon(Icons.sell_outlined),
                                title: Text(c.name),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Đổi tên',
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: enabled ? () => _rename(c) : null,
                                    ),
                                    IconButton(
                                      tooltip: 'Xóa',
                                      icon: const Icon(Icons.delete_outline_rounded),
                                      onPressed: enabled ? () => _delete(c) : null,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('category-name-field'),
                      controller: _name,
                      enabled: enabled,
                      maxLength: 50,
                      decoration: InputDecoration(
                        hintText: 'Ví dụ: Tiền nhà, Ăn uống…',
                        border: const OutlineInputBorder(),
                        errorText: _createError,
                      ),
                      onSubmitted: (_) => _create(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: FilledButton(onPressed: enabled ? _create : null, child: const Text('Thêm')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
