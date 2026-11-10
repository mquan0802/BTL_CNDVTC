import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/money/money.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/safe_dropdown_form_field.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/queue/outbox_store.dart';
import '../../groups/data/groups_service.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../data/expenses_service.dart';
import '../domain/split_method.dart';

/// Đọc từ kho cục bộ; bỏ qua trạng thái "chưa từng tải" (null) để form chờ tới khi có dữ liệu.
final _myGroupsForExpenseProvider =
    StreamProvider.autoDispose<List<GroupSummary>>(
  (ref) => ref
      .watch(groupsRepositoryProvider)
      .watchMyGroups()
      .where((g) => g != null)
      .map((g) => g!),
);

/// Phát `null` khi kho chưa từng tải nhóm này — khác với G3-6, nơi màn luôn chờ có dữ liệu;
/// ở đây ngoại tuyến phải báo rõ "cần mạng" thay vì quay mãi (spec G3-7, Mục 6.1).
final _groupDetailForExpenseProvider =
    StreamProvider.autoDispose.family<GroupDetail?, String>((ref, groupId) {
  ref.read(groupSyncEngineProvider).refresh(groupId);
  return ref.watch(groupsRepositoryProvider).watchGroupDetail(groupId);
});

final _expenseDetailProvider =
    FutureProvider.autoDispose.family<ExpenseDetail, String>(
  (ref, expenseId) {
    ref.refetchOnReconnect();
    return ref.watch(expensesServiceProvider).getExpense(expenseId);
  },
);

final _queuedOpProvider = FutureProvider.autoDispose.family<OutboxOp?, String>(
  (ref, localId) => ref.watch(outboxStoreProvider).find(localId),
);

class CreateExpenseScreen extends ConsumerStatefulWidget {
  const CreateExpenseScreen(
      {this.groupId,
      this.expenseId,
      this.pendingLocalId,
      this.deadLocalId,
      super.key});

  /// Có sẵn khi mở từ trong một nhóm cụ thể; null khi mở từ Trang chủ (người
  /// dùng tự chọn nhóm trong form).
  final String? groupId;

  /// Có sẵn khi mở để SỬA một khoản chi đã đồng bộ; null khi tạo mới hoặc sửa mục trong hàng đợi.
  final String? expenseId;

  /// Sửa một khoản chi đang chờ trong hàng đợi (chưa đồng bộ).
  final String? pendingLocalId;

  /// Sửa và gửi lại một khoản chi trong hàng đợi chết.
  final String? deadLocalId;

  @override
  ConsumerState<CreateExpenseScreen> createState() =>
      _CreateExpenseScreenState();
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
  String? _existingReceiptUrl;
  bool _isSubmitting = false;

  // Chỉ có giá trị khi sửa (widget.expenseId != null), lấy từ ExpenseDetail.
  bool _prefilled = false;
  String _status = 'ACTIVE';
  int _version = 1;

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

  bool get _isEditing => widget.expenseId != null;

  String? get _queuedLocalId => widget.pendingLocalId ?? widget.deadLocalId;

  /// Máy mất mạng, hay máy chủ không với tới được dù máy vẫn có mạng — hai lý do khác
  /// nhau cùng đẩy thao tác vào hàng đợi, nhưng người dùng cần biết đúng chuyện gì.
  ConnectivityState get _connectivity => ref.read(connectivityStateProvider);

  @override
  Widget build(BuildContext context) {
    final lockedToGroup = widget.groupId != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing || _queuedLocalId != null
            ? 'Sửa khoản chi'
            : 'Thêm khoản chi'),
      ),
      body: lockedToGroup
          ? AsyncValueView(
              value: ref.watch(_groupDetailForExpenseProvider(widget.groupId!)),
              onRetry: () => ref
                  .invalidate(_groupDetailForExpenseProvider(widget.groupId!)),
              loading: (context) => _formSkeleton(),
              data: (group) {
                if (group == null) return _groupMissing();
                if (_isEditing) {
                  return AsyncValueView(
                    value: ref.watch(_expenseDetailProvider(widget.expenseId!)),
                    onRetry: () => ref
                        .invalidate(_expenseDetailProvider(widget.expenseId!)),
                    loading: (context) => _formSkeleton(),
                    data: (detail) =>
                        _buildForm(context, group: group, detail: detail),
                  );
                }
                final queuedId = _queuedLocalId;
                if (queuedId == null)
                  return _buildForm(context, group: group, detail: null);
                return AsyncValueView(
                  value: ref.watch(_queuedOpProvider(queuedId)),
                  loading: (context) => _formSkeleton(),
                  data: (op) {
                    if (op == null) {
                      return const EmptyStateView(
                          message:
                              'Khoản chi này đã được gửi lên máy chủ hoặc đã bị xóa');
                    }
                    if (!_prefilled) {
                      _prefillFromBody(op.body);
                      _prefilled = true;
                    }
                    return _buildForm(context, group: group, detail: null);
                  },
                );
              },
            )
          : AsyncValueView(
              value: ref.watch(_myGroupsForExpenseProvider),
              onRetry: () => ref.invalidate(_myGroupsForExpenseProvider),
              loading: (context) => _formSkeleton(),
              data: (groups) => _buildGroupPickerThenForm(context, groups),
            ),
    );
  }

  /// Kho chưa có nhóm: có mạng thì chờ lượt đồng bộ đầu; ngoại tuyến thì nói rõ cần mạng.
  Widget _groupMissing() => ref.watch(deviceOnlineProvider)
      ? _formSkeleton()
      : const EmptyStateView(
          message: 'Cần kết nối mạng một lần để tải nhóm này',
          icon: Icons.cloud_off_rounded);

  /// Điền form từ request body đã xếp hàng — giữ được cả % và số suất gốc (khác `_prefillFromDetail`).
  void _prefillFromBody(Map<String, dynamic> body) {
    _titleController.text = body['title'] as String;
    _descriptionController.text = body['description'] as String? ?? '';
    _amountController.text = body['amount'] as String;
    _selectedPayerMemberId = body['paidByMemberId'] as String;
    _spentAt = DateTime.parse(body['spentAt'] as String).toLocal();
    _existingReceiptUrl = body['receiptUrl'] as String?;
    final split = body['split'] as Map<String, dynamic>;
    switch (split['kind']) {
      case 'EXACT':
        _splitMethod = SplitMethod.exact;
        (split['amounts'] as Map<String, dynamic>).forEach((id, v) =>
            _controllerFor(_exactControllers, id).text = v as String);
      case 'PERCENTAGE':
        _splitMethod = SplitMethod.percentage;
        (split['percents'] as Map<String, dynamic>).forEach((id, v) {
          final p = v as num;
          _controllerFor(_percentControllers, id).text =
              p == p.roundToDouble() ? '${p.toInt()}' : '$p';
        });
      case 'SHARE':
        _splitMethod = SplitMethod.share;
        (split['shares'] as Map<String, dynamic>).forEach((id, v) =>
            _controllerFor(_shareControllers, id).text = v as String);
      default:
        _splitMethod = SplitMethod.equal;
        _equalParticipants
            .addAll((split['participants'] as List<dynamic>).cast<String>());
    }
  }

  /// Khung form đang tải — vài cặp "nhãn + ô nhập" giống hệt form thật, dùng
  /// chung cho cả 3 chỗ chờ dữ liệu (chọn nhóm, chi tiết nhóm, sửa khoản chi).
  Widget _formSkeleton() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: const [
        SkeletonFormField(labelWidth: 90),
        SizedBox(height: 20),
        SkeletonFormField(labelWidth: 110),
        SizedBox(height: 20),
        SkeletonFormField(labelWidth: 70),
        SizedBox(height: 20),
        SkeletonFormField(labelWidth: 100),
      ],
    );
  }

  /// Khi chưa có `groupId`: hiện dropdown chọn nhóm trước; sau khi chọn mới
  /// tải chi tiết nhóm (thành viên) để hiện phần còn lại của form.
  Widget _buildGroupPickerThenForm(
      BuildContext context, List<GroupSummary> groups) {
    final selectable = groups.where((g) => g.status != 'ARCHIVED').toList();

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Thuộc nhóm',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SafeDropdownFormField<String>(
            initialValue: _selectedGroupId,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            hint: const Text('Chọn nhóm'),
            items: [
              for (final g in selectable)
                DropdownMenuItem(value: g.id, child: Text(g.name)),
            ],
            onChanged: (value) => setState(() => _selectedGroupId = value),
          ),
          const SizedBox(height: 16),
          if (_selectedGroupId != null)
            Expanded(
              child: AsyncValueView(
                value: ref
                    .watch(_groupDetailForExpenseProvider(_selectedGroupId!)),
                onRetry: () => ref.invalidate(
                    _groupDetailForExpenseProvider(_selectedGroupId!)),
                loading: (context) => _formSkeleton(),
                data: (group) => group == null
                    ? _groupMissing()
                    : _buildForm(context, group: group, detail: null),
              ),
            ),
        ],
      ),
    );
  }

  /// Điền sẵn form từ khoản chi có sẵn — chỉ chạy đúng 1 lần (canh bằng
  /// `_prefilled`) để không ghi đè những gì người dùng đang gõ dở ở lần build
  /// lại sau đó.
  void _prefillFromDetail(ExpenseDetail detail) {
    _titleController.text = detail.title;
    _descriptionController.text = detail.description ?? '';
    _amountController.text = detail.amount;
    _selectedPayerMemberId = detail.paidByMemberId;
    _spentAt = detail.spentAt.toLocal();
    _existingReceiptUrl = detail.receiptUrl;
    _status = detail.status;
    _version = detail.version;

    _splitMethod = switch (detail.splitType) {
      'EQUAL' => SplitMethod.equal,
      'EXACT' => SplitMethod.exact,
      'PERCENTAGE' => SplitMethod.percentage,
      'SHARE' => SplitMethod.share,
      _ => SplitMethod.equal,
    };

    switch (_splitMethod) {
      case SplitMethod.equal:
        _equalParticipants.addAll(detail.shares.map((s) => s.groupMemberId));
      case SplitMethod.exact:
        for (final share in detail.shares) {
          _controllerFor(_exactControllers, share.groupMemberId).text =
              share.amount;
        }
      case SplitMethod.percentage:
      case SplitMethod.share:
        // Backend không lưu lại % hay số suất gốc, chỉ lưu số tiền đã tính —
        // không điền lại chính xác được. Giữ đúng kiểu chia đã chọn, để trống
        // ô nhập; người dùng phải tự nhập lại nếu muốn đổi số tiền/người trả
        // (đúng giới hạn `currentSplitInput` đã có sẵn ở backend).
        break;
    }
  }

  Widget _buildForm(BuildContext context,
      {required GroupDetail group, required ExpenseDetail? detail}) {
    if (detail != null && !_prefilled) {
      _prefillFromDetail(detail);
      _prefilled = true;
    }

    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    if (_selectedPayerMemberId == null) {
      final matches = group.members.where((m) => m.userId == myUserId);
      _selectedPayerMemberId = matches.isEmpty ? null : matches.first.id;
    }

    final isLocked = _isEditing && _status == 'LOCKED';
    // LOCKED ẩn hẳn phần số tiền/chia nên không tính preview — không có gì để
    // báo lỗi, và các ô nhập PERCENTAGE/SHARE để trống do không điền lại được
    // (xem `_prefillFromDetail`) không được phép khóa nút Lưu ở chế độ này.
    final splitPreview = isLocked ? null : _currentPreview();
    final hasSplitError = splitPreview != null &&
        (splitPreview.error != null || splitPreview.shares == null);
    final connectivity = ref.watch(connectivityStateProvider);
    final offline = connectivity != ConnectivityState.online;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Tên khoản chi',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _titleController,
            decoration: const InputDecoration(
              hintText: 'Ví dụ: Cà phê Túi Mơ To, Homestay...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Mô tả (không bắt buộc)',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _descriptionController,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Ghi chú thêm chi tiết cho khoản chi này...',
              border: OutlineInputBorder(),
            ),
          ),
          if (isLocked) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline_rounded, size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Khoản chi đã khóa (nhóm đã có thanh toán) — chỉ sửa được tên, mô tả và ảnh hóa đơn. '
                      'Tạo khoản chi mới nếu cần bù số tiền chênh lệch.',
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 16),
            const Text('Số tiền (VNĐ)',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(border: OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            const Text('Người trả tiền',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SafeDropdownFormField<String>(
              initialValue: _selectedPayerMemberId,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              items: [
                for (final m in group.members)
                  DropdownMenuItem(value: m.id, child: Text(m.displayName)),
              ],
              onChanged: (value) =>
                  setState(() => _selectedPayerMemberId = value),
            ),
            const SizedBox(height: 16),
            const Text('Thời điểm chi',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => _pickSpentAt(context),
              child: Text(_formatSpentAt(_spentAt)),
            ),
            const SizedBox(height: 20),
            const Text('Phương thức chia',
                style: TextStyle(fontWeight: FontWeight.w600)),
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
            _buildSplitSummary(group, splitPreview!),
          ],
          const SizedBox(height: 20),
          const Text('Ảnh hóa đơn (không bắt buộc)',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          if (_pickedReceipt != null)
            Stack(
              children: [
                Image.file(File(_pickedReceipt!.path),
                    height: 120, fit: BoxFit.cover),
                Positioned(
                  right: 0,
                  child: IconButton(
                    icon: const Icon(Icons.close, color: Colors.red),
                    onPressed: () => setState(() => _pickedReceipt = null),
                  ),
                ),
              ],
            )
          else if (_existingReceiptUrl != null)
            Stack(
              children: [
                Image.network(_existingReceiptUrl!,
                    height: 120, fit: BoxFit.cover),
                Positioned(
                  right: 0,
                  child: IconButton(
                    tooltip: 'Đổi ảnh khác',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: _pickReceiptImage,
                  ),
                ),
              ],
            )
          else ...[
            OutlinedButton.icon(
              onPressed: offline ? null : _pickReceiptImage,
              icon: const Icon(Icons.image_outlined),
              label: const Text('Chọn ảnh'),
            ),
            if (offline)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  connectivity == ConnectivityState.deviceOffline
                      ? 'Cần mạng để đính kèm ảnh — có thể thêm sau khi đồng bộ'
                      : 'Không kết nối được máy chủ — có thể thêm ảnh sau',
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: (_isSubmitting || hasSplitError)
                  ? null
                  : () => _submit(group),
              child: _isSubmitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(_isEditing ? 'Lưu thay đổi' : 'Lưu khoản chi'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submit(GroupDetail group) async {
    final isLocked = _isEditing && _status == 'LOCKED';

    if (!isLocked) {
      final preview = _currentPreview();
      if (preview.error != null || preview.shares == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(preview.error ?? 'Kiểm tra lại phần chia')),
        );
        return;
      }
    }
    if (_selectedPayerMemberId == null ||
        _amountController.text.isEmpty ||
        _titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Điền đủ tên khoản chi, số tiền và người trả tiền')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      String? receiptUrl;
      if (_pickedReceipt != null) {
        receiptUrl = await _uploadReceipt(_pickedReceipt!);
      }

      if (!_isEditing) {
        await _saveToOutbox(group, receiptUrl ?? _existingReceiptUrl);
        return;
      }

      // Sửa khoản chi ĐÃ đồng bộ: vẫn gọi thẳng API, bắt buộc có mạng (spec G3-7, quyết định 2).
      final result = await ref
          .read(expensesServiceProvider)
          .updateExpense(widget.expenseId!, {
        'title': _titleController.text.trim(),
        if (_descriptionController.text.trim().isNotEmpty)
          'description': _descriptionController.text.trim(),
        if (receiptUrl != null) 'receiptUrl': receiptUrl,
        'version': _version,
        // LOCKED (QT-16): không được gửi các key này dù giá trị không đổi —
        // backend chặn thẳng nếu thấy có mặt, xem Mục 7.4.
        if (!isLocked) ...{
          'amount': _amountController.text,
          'paidByMemberId': _selectedPayerMemberId,
          'spentAt': _spentAt.toUtc().toIso8601String(),
          'split': buildSplitPayload(
            method: _splitMethod,
            participants: _equalParticipants.toList(),
            amounts: _exactControllers
                .map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
            percents: _percentControllers
                .map((k, c) => MapEntry(k, double.tryParse(c.text) ?? 0)),
            shares: _shareControllers
                .map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
          ),
        },
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Đã lưu thay đổi')));
        Navigator.of(context)
            .pop(ExpenseChangeResult(summary: result, wasEdit: true));
      }
    } on OutboxEditRejected catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppFailure.fromDio(e).message ??
                  (_isEditing
                      ? 'Không lưu được thay đổi'
                      : 'Không tạo được khoản chi'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// Một đường ghi (spec G3-7, quyết định 3): lưu vào hàng đợi trên đĩa trước, gửi ngầm, đóng màn ngay.
  Future<void> _saveToOutbox(GroupDetail group, String? receiptUrl) async {
    final myUserId = ref.read(userProfileNotifierProvider).value?.id;
    if (myUserId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chưa tải được hồ sơ, thử lại sau')));
      return;
    }
    final shares = _currentPreview().shares!;
    final spentAt = _spentAt.toUtc().toIso8601String();
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    final body = <String, dynamic>{
      'title': title,
      if (description.isNotEmpty) 'description': description,
      'amount': _amountController.text,
      'paidByMemberId': _selectedPayerMemberId,
      'spentAt': spentAt,
      if (receiptUrl != null) 'receiptUrl': receiptUrl,
      'split': buildSplitPayload(
        method: _splitMethod,
        participants: _equalParticipants.toList(),
        amounts: _exactControllers
            .map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
        percents: _percentControllers
            .map((k, c) => MapEntry(k, double.tryParse(c.text) ?? 0)),
        shares: _shareControllers
            .map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
      ),
    };
    final preview = <String, dynamic>{
      'title': title,
      'description': description.isEmpty ? null : description,
      'amount': _amountController.text,
      'paidByMemberId': _selectedPayerMemberId,
      'spentAt': spentAt,
      'shares': [
        for (final e in shares.entries)
          {'groupMemberId': e.key, 'amount': e.value},
      ],
    };

    final outbox = ref.read(outboxStoreProvider);
    if (widget.pendingLocalId != null) {
      await outbox.updatePending(widget.pendingLocalId!,
          body: body, preview: preview);
    } else if (widget.deadLocalId != null) {
      await outbox.revive(widget.deadLocalId!, body: body, preview: preview);
    } else {
      await outbox.enqueueCreate(
          groupId: group.id,
          ownerUserId: myUserId,
          body: body,
          preview: preview);
    }
    unawaited(ref.read(outboxSenderProvider).flush());

    if (!mounted) return;
    final message = switch (_connectivity) {
      ConnectivityState.deviceOffline => 'Đã lưu, sẽ đồng bộ khi có mạng',
      ConnectivityState.serverDown =>
        'Đã lưu, sẽ đồng bộ khi máy chủ phản hồi lại',
      ConnectivityState.online =>
        _queuedLocalId != null ? 'Đã lưu thay đổi' : 'Đã thêm khoản chi',
    };
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    Navigator.of(context).pop();
  }

  /// Bước 1 của luồng lưu (Mục 5 spec): upload trước, lỗi thì dừng lại —
  /// không gọi tạo khoản chi nếu ảnh không lên được.
  Future<String> _uploadReceipt(XFile file) async {
    final dio = ref.read(dioProvider);
    final bytes = await file.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) {
      throw Exception('Ảnh vượt quá giới hạn 5MB');
    }
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: file.name),
    });
    final response =
        await dio.post<Map<String, dynamic>>('/upload/image', data: formData);
    final payload = response.data ?? {};
    final data = payload['data'] is Map<String, dynamic>
        ? payload['data'] as Map<String, dynamic>
        : payload;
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
    final file =
        await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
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
              _amountRow(
                  m.displayName, _controllerFor(_exactControllers, m.id)),
          ],
        );
      case SplitMethod.percentage:
        return Column(
          children: [
            for (final m in group.members)
              _percentRow(
                  m.displayName, _controllerFor(_percentControllers, m.id)),
          ],
        );
      case SplitMethod.share:
        return Column(
          children: [
            for (final m in group.members)
              _amountRow(
                  m.displayName, _controllerFor(_shareControllers, m.id)),
          ],
        );
    }
  }

  TextEditingController _controllerFor(
      Map<String, TextEditingController> pool, String memberId) {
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
              decoration: const InputDecoration(
                  isDense: true, border: OutlineInputBorder()),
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
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))
              ],
              decoration: const InputDecoration(
                  isDense: true, suffixText: '%', border: OutlineInputBorder()),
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
        amounts: _exactControllers
            .map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
        percents: _percentControllers
            .map((k, c) => MapEntry(k, double.tryParse(c.text) ?? 0)),
        shares: _shareControllers
            .map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
      );
      final shares = computeShares(amount, _selectedPayerMemberId!, input);
      return (shares: shares, error: null);
    } on SplitValidationError catch (e) {
      return (shares: null, error: e.message);
    } on Object {
      return (shares: null, error: null);
    }
  }

  Widget _buildSplitSummary(GroupDetail group,
      ({Map<String, String>? shares, String? error}) preview) {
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
            '${_memberName(group, entry.key)}: ${formatVndForDisplay(entry.value)}'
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

    final time = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_spentAt));
    if (time == null) return;

    setState(() {
      _spentAt =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  String _formatSpentAt(DateTime value) {
    final h = value.hour.toString().padLeft(2, '0');
    final m = value.minute.toString().padLeft(2, '0');
    return '${value.day}/${value.month}/${value.year} $h:$m';
  }
}
