import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/money/money.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../groups/data/groups_service.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../data/expenses_service.dart';
import '../domain/split_method.dart';

final _myGroupsForExpenseProvider = FutureProvider.autoDispose<List<GroupSummary>>(
  (ref) => ref.watch(groupsServiceProvider).listMyGroups(),
);

final _groupDetailForExpenseProvider = FutureProvider.autoDispose.family<GroupDetail, String>(
  (ref, groupId) => ref.watch(groupsServiceProvider).getDetail(groupId),
);

class CreateExpenseScreen extends ConsumerStatefulWidget {
  const CreateExpenseScreen({this.groupId, super.key});

  /// Có sẵn khi mở từ trong một nhóm cụ thể; null khi mở từ Trang chủ (người
  /// dùng tự chọn nhóm trong form).
  final String? groupId;

  @override
  ConsumerState<CreateExpenseScreen> createState() => _CreateExpenseScreenState();
}

class _CreateExpenseScreenState extends ConsumerState<CreateExpenseScreen> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _amountController = TextEditingController();

  String? _selectedGroupId;
  String? _selectedPayerMemberId;
  DateTime _spentAt = DateTime.now();

  SplitMethod _splitMethod = SplitMethod.equal;
  final Set<String> _equalParticipants = {};
  final Map<String, TextEditingController> _exactControllers = {};
  final Map<String, TextEditingController> _percentControllers = {};
  final Map<String, TextEditingController> _shareControllers = {};

  XFile? _pickedReceipt;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedGroupId = widget.groupId;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lockedToGroup = widget.groupId != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Thêm khoản chi')),
      body: lockedToGroup
          ? AsyncValueView(
              value: ref.watch(_groupDetailForExpenseProvider(widget.groupId!)),
              onRetry: () => ref.invalidate(_groupDetailForExpenseProvider(widget.groupId!)),
              data: (group) => _buildForm(context, group: group),
            )
          : AsyncValueView(
              value: ref.watch(_myGroupsForExpenseProvider),
              onRetry: () => ref.invalidate(_myGroupsForExpenseProvider),
              data: (groups) => _buildGroupPickerThenForm(context, groups),
            ),
    );
  }

  /// Khi chưa có `groupId`: hiện dropdown chọn nhóm trước; sau khi chọn mới
  /// tải chi tiết nhóm (thành viên) để hiện phần còn lại của form.
  Widget _buildGroupPickerThenForm(BuildContext context, List<GroupSummary> groups) {
    final selectable = groups.where((g) => g.status != 'ARCHIVED').toList();

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Thuộc nhóm', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _selectedGroupId,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            hint: const Text('Chọn nhóm'),
            items: [
              for (final g in selectable) DropdownMenuItem(value: g.id, child: Text(g.name)),
            ],
            onChanged: (value) => setState(() => _selectedGroupId = value),
          ),
          const SizedBox(height: 16),
          if (_selectedGroupId != null)
            Expanded(
              child: AsyncValueView(
                value: ref.watch(_groupDetailForExpenseProvider(_selectedGroupId!)),
                onRetry: () => ref.invalidate(_groupDetailForExpenseProvider(_selectedGroupId!)),
                data: (group) => _buildForm(context, group: group),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildForm(BuildContext context, {required GroupDetail group}) {
    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    if (_selectedPayerMemberId == null) {
      final matches = group.members.where((m) => m.userId == myUserId);
      _selectedPayerMemberId = matches.isEmpty ? null : matches.first.id;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Tên khoản chi', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _titleController,
            decoration: const InputDecoration(
              hintText: 'Ví dụ: Cà phê Túi Mơ To, Homestay...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Mô tả (không bắt buộc)', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _descriptionController,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Ghi chú thêm chi tiết cho khoản chi này...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Số tiền (VNĐ)', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          const Text('Người trả tiền', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _selectedPayerMemberId,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: [
              for (final m in group.members) DropdownMenuItem(value: m.id, child: Text(m.displayName)),
            ],
            onChanged: (value) => setState(() => _selectedPayerMemberId = value),
          ),
          const SizedBox(height: 16),
          const Text('Thời điểm chi', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _pickSpentAt(context),
            child: Text(_formatSpentAt(_spentAt)),
          ),
          const SizedBox(height: 20),
          const Text('Phương thức chia', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final method in SplitMethod.values)
                ChoiceChip(
                  label: Text(_splitMethodLabel(method)),
                  selected: _splitMethod == method,
                  onSelected: (_) => setState(() => _splitMethod = method),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _buildSplitInputs(group),
          const SizedBox(height: 8),
          _buildSplitSummary(group),
          const SizedBox(height: 20),
          const Text('Ảnh hóa đơn (không bắt buộc)', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          if (_pickedReceipt != null)
            Stack(
              children: [
                Image.file(File(_pickedReceipt!.path), height: 120, fit: BoxFit.cover),
                Positioned(
                  right: 0,
                  child: IconButton(
                    icon: const Icon(Icons.close, color: Colors.red),
                    onPressed: () => setState(() => _pickedReceipt = null),
                  ),
                ),
              ],
            )
          else
            OutlinedButton.icon(
              onPressed: _pickReceiptImage,
              icon: const Icon(Icons.image_outlined),
              label: const Text('Chọn ảnh'),
            ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _isSubmitting ? null : () => _submit(group),
              child: _isSubmitting
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Lưu khoản chi'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submit(GroupDetail group) async {
    final preview = _currentPreview();
    if (preview.error != null || preview.shares == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(preview.error ?? 'Kiểm tra lại phần chia')),
      );
      return;
    }
    if (_selectedPayerMemberId == null ||
        _amountController.text.isEmpty ||
        _titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Điền đủ tên khoản chi, số tiền và người trả tiền')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      String? receiptUrl;
      if (_pickedReceipt != null) {
        receiptUrl = await _uploadReceipt(_pickedReceipt!);
      }

      final split = buildSplitPayload(
        method: _splitMethod,
        participants: _equalParticipants.toList(),
        amounts: _exactControllers.map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
        percents: _percentControllers.map((k, c) => MapEntry(k, double.tryParse(c.text) ?? 0)),
        shares: _shareControllers.map((k, c) => MapEntry(k, int.tryParse(c.text) ?? 0)),
      );

      await ref.read(expensesServiceProvider).createExpense(group.id, {
        'title': _titleController.text.trim(),
        if (_descriptionController.text.trim().isNotEmpty) 'description': _descriptionController.text.trim(),
        'amount': _amountController.text,
        'paidByMemberId': _selectedPayerMemberId,
        'spentAt': _spentAt.toUtc().toIso8601String(),
        if (receiptUrl != null) 'receiptUrl': receiptUrl,
        'split': split,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã thêm khoản chi')));
        Navigator.of(context).pop(true);
      }
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppFailure.fromDio(e).message ?? 'Không tạo được khoản chi')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// Bước 1 của luồng lưu (Mục 5 spec): upload trước, lỗi thì dừng lại —
  /// không gọi tạo khoản chi nếu ảnh không lên được.
  Future<String> _uploadReceipt(XFile file) async {
    final dio = ref.read(dioProvider);
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(file.path, filename: file.name),
    });
    final response = await dio.post<Map<String, dynamic>>('/upload/image', data: formData);
    final payload = response.data ?? {};
    final data = payload['data'] is Map<String, dynamic> ? payload['data'] as Map<String, dynamic> : payload;
    final url = data['secure_url'] as String? ?? data['url'] as String?;
    if (url == null || url.isEmpty) {
      throw Exception('Không lấy được đường dẫn ảnh sau khi tải lên');
    }
    return url;
  }

  /// Chỉ chọn ảnh cục bộ — KHÔNG upload ở đây. Upload trễ tới lúc bấm Lưu
  /// (Task 8), để không sinh ảnh mồ côi trên Cloudinary nếu người dùng
  /// chọn ảnh rồi không lưu khoản chi.
  Future<void> _pickReceiptImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (file == null) return;
    setState(() => _pickedReceipt = file);
  }

  String _splitMethodLabel(SplitMethod method) => switch (method) {
        SplitMethod.equal => 'Chia đều',
        SplitMethod.percentage => 'Phần trăm',
        SplitMethod.exact => 'Tùy chỉnh',
        SplitMethod.share => 'Theo suất',
      };

  Widget _buildSplitInputs(GroupDetail group) {
    switch (_splitMethod) {
      case SplitMethod.equal:
        if (_equalParticipants.isEmpty) {
          _equalParticipants.addAll(group.members.map((m) => m.id));
        }
        return Column(
          children: [
            for (final m in group.members)
              CheckboxListTile(
                title: Text(m.displayName),
                value: _equalParticipants.contains(m.id),
                onChanged: (checked) => setState(() {
                  if (checked == true) {
                    _equalParticipants.add(m.id);
                  } else {
                    _equalParticipants.remove(m.id);
                  }
                }),
              ),
          ],
        );
      case SplitMethod.exact:
        return Column(
          children: [
            for (final m in group.members)
              _amountRow(m.displayName, _controllerFor(_exactControllers, m.id)),
          ],
        );
      case SplitMethod.percentage:
        return Column(
          children: [
            for (final m in group.members)
              _percentRow(m.displayName, _controllerFor(_percentControllers, m.id)),
          ],
        );
      case SplitMethod.share:
        return Column(
          children: [
            for (final m in group.members)
              _shareRow(m.displayName, _controllerFor(_shareControllers, m.id)),
          ],
        );
    }
  }

  TextEditingController _controllerFor(Map<String, TextEditingController> pool, String memberId) {
    return pool.putIfAbsent(memberId, () => TextEditingController());
  }

  Widget _amountRow(String name, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(name)),
          SizedBox(
            width: 120,
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    );
  }

  Widget _percentRow(String name, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(name)),
          SizedBox(
            width: 90,
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
              decoration: const InputDecoration(isDense: true, suffixText: '%', border: OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    );
  }

  Widget _shareRow(String name, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(name)),
          SizedBox(
            width: 70,
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    );
  }

  /// Kết quả chia xem trước, hoặc thông báo lỗi — tính lại mỗi lần build bằng
  /// đúng `computeShares` mà backend dùng, không đợi gọi API mới biết sai.
  ({Map<String, String>? shares, String? error}) _currentPreview() {
    final amount = _amountController.text;
    if (amount.isEmpty || _selectedPayerMemberId == null) {
      return (shares: null, error: null);
    }
    try {
      final input = toSplitInput(
        method: _splitMethod,
        participants: _equalParticipants.toList(),
        amounts: _exactControllers.map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
        percents: _percentControllers.map((k, c) => MapEntry(k, double.tryParse(c.text) ?? 0)),
        shares: _shareControllers.map((k, c) => MapEntry(k, int.tryParse(c.text) ?? 0)),
      );
      final shares = computeShares(amount, _selectedPayerMemberId!, input);
      return (shares: shares, error: null);
    } on SplitValidationError catch (e) {
      return (shares: null, error: e.message);
    } on Object {
      return (shares: null, error: null);
    }
  }

  Widget _buildSplitSummary(GroupDetail group) {
    final preview = _currentPreview();
    if (preview.error != null) {
      return Text(preview.error!, style: const TextStyle(color: Colors.red));
    }
    final shares = preview.shares;
    if (shares == null) return const SizedBox.shrink();

    final orderedIds = switch (_splitMethod) {
      SplitMethod.equal => _equalParticipants.toList(),
      SplitMethod.exact => _exactControllers.keys.toList(),
      SplitMethod.percentage => _percentControllers.keys.toList(),
      SplitMethod.share => _shareControllers.keys.toList(),
    };
    final note = roundingNoteFor(
      method: _splitMethod,
      payerId: _selectedPayerMemberId ?? '',
      orderedParticipantIds: orderedIds,
      computedShares: shares,
      totalAmount: _amountController.text,
    );
    final firstId = orderedIds.isEmpty ? null : orderedIds.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in shares.entries)
          Text(
            '${_memberName(group, entry.key)}: ${entry.value}đ'
            '${note != null && entry.key == firstId ? ' ($note)' : ''}',
          ),
      ],
    );
  }

  String _memberName(GroupDetail group, String memberId) {
    final matches = group.members.where((m) => m.id == memberId);
    return matches.isEmpty ? memberId : matches.first.displayName;
  }

  Future<void> _pickSpentAt(BuildContext context) async {
    final date = await showDatePicker(
      context: context,
      initialDate: _spentAt,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !context.mounted) return;

    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_spentAt));
    if (time == null) return;

    setState(() {
      _spentAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  String _formatSpentAt(DateTime value) {
    final h = value.hour.toString().padLeft(2, '0');
    final m = value.minute.toString().padLeft(2, '0');
    return '${value.day}/${value.month}/${value.year} $h:$m';
  }
}
