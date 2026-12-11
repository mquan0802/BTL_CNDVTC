import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/money/money.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/card_back_button.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/safe_dropdown_form_field.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/queue/outbox_store.dart';
import '../../../core/offline/storage/local_store.dart';
import '../../../core/offline/sync/clock_offset.dart';
import '../../groups/data/groups_service.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../data/expense_categories_service.dart';
import '../domain/expense_approval.dart';
import '../domain/expense_diff.dart';
import '../domain/split_method.dart';
import 'expense_categories_sheet.dart';
import 'receipt_viewer.dart';
import '../../../core/widgets/snack_bar_now.dart';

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

/// Nguồn sửa khoản chi đã đồng bộ (spec G3-8, Mục 7.4): đọc kho + thao tác đang chờ, không gọi máy chủ.
/// `base` = bản để so khi tính phần đổi; `current` = giá trị điền sẵn; `status` = trạng thái mới nhất đã biết.
typedef _EditSource = ({
  Map<String, dynamic> base,
  Map<String, dynamic> current,
  String status,
  OutboxOp? op,
});

final _editSourceProvider = FutureProvider.autoDispose
    .family<_EditSource?, ({String groupId, String expenseId})>(
        (ref, key) async {
  final stored = await ref
      .watch(localStoreProvider)
      .get(Boxes.expenses, Boxes.itemKey(key.groupId, key.expenseId));
  // Phải biết chủ để tìm thao tác đang chờ — hồ sơ chưa tải xong thì chờ, không đọc `.value` null
  // (đọc nhầm null sẽ điền form từ bản cũ trong kho, bỏ qua thay đổi đang chờ).
  final profile = ref.watch(userProfileNotifierProvider);
  final owner = profile.hasValue
      ? profile.value?.id
      : await ref
          .watch(userProfileNotifierProvider.future)
          .then<String?>((p) => p.id, onError: (Object _) => null);
  final op = owner == null
      ? null
      : await ref.watch(outboxStoreProvider).opForExpense(owner, key.expenseId);
  final base = op?.base ?? stored;
  if (base == null) return null;
  return (
    base: base,
    current: op?.preview ?? stored ?? base,
    status: (stored ?? base)['status'] as String? ?? 'ACTIVE',
    op: op,
  );
});

final _queuedOpProvider = FutureProvider.autoDispose.family<OutboxOp?, String>(
  (ref, localId) => ref.watch(outboxStoreProvider).find(localId),
);

class CreateExpenseScreen extends ConsumerStatefulWidget {
  const CreateExpenseScreen(
      {this.groupId,
      this.expenseId,
      this.pendingLocalId,
      this.deadLocalId,
      this.conflictLocalId,
      this.compensateLocalId,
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

  /// Gộp tay một xung đột (spec G3-8, Mục 7.3): điền bản của bạn, so với ảnh chụp bản máy chủ.
  final String? conflictLocalId;

  /// Tạo khoản chi bù chênh lệch cho một xung đột LOCKED.
  final String? compensateLocalId;

  @override
  ConsumerState<CreateExpenseScreen> createState() =>
      _CreateExpenseScreenState();
}

const _receiptThumbLabel = 'Ảnh hóa đơn, chạm để phóng to';

/// "0150000" → "150000": `parseMoney` chỉ nhận chuỗi chuẩn hóa, số 0 thừa ở đầu làm phần chia
/// lỗi ngầm (nút Lưu xám không rõ lý do). Giữ nguyên một chữ "0" để còn báo "lớn hơn 0".
final _noLeadingZeros = TextInputFormatter.withFunction((oldValue, newValue) {
  final text = newValue.text.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  return text == newValue.text
      ? newValue
      : TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
});

class _CreateExpenseScreenState extends ConsumerState<CreateExpenseScreen> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _amountController = TextEditingController();

  String? _selectedGroupId;
  String? _selectedPayerMemberId;
  DateTime _spentAt = DateTime.now();

  SplitMethod _splitMethod = SplitMethod.equal;
  final Set<String> _equalParticipants = {};

  /// Nhóm mà `_equalParticipants` đang thuộc về — null khi chưa điền mặc định lần nào.
  String? _participantsGroupId;
  final Map<String, TextEditingController> _exactControllers = {};
  final Map<String, TextEditingController> _percentControllers = {};

  /// Ảnh đã chọn, đọc sẵn thành bytes: `Image.file`/`dart:io` không chạy trên Flutter Web, bytes thì chạy mọi nền.
  ({String name, Uint8List bytes})? _pickedReceipt;
  String? _existingReceiptUrl;

  /// Danh mục của nhóm (không bắt buộc); null = không có danh mục.
  String? _categoryId;
  bool _isSubmitting = false;

  bool _prefilled = false;
  String _status = 'ACTIVE';

  /// Bản gốc để tính phần đổi (sửa khoản đã đồng bộ / gộp tay); null khi tạo mới.
  Map<String, dynamic>? _changeBase;

  /// Giá trị đang chờ (hoặc bản của bạn khi gộp tay) — nguồn phần tiền khi khoản đã khóa.
  Map<String, dynamic>? _changeCurrent;

  /// `split` gốc của thao tác đang chờ (giữ được % mà máy chủ không lưu).
  Map<String, dynamic>? _pendingSplit;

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
    for (final c in [..._exactControllers.values, ..._percentControllers.values]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Đổi nhóm (mở từ Trang chủ): người trả, danh mục, phần chia đều là id của nhóm cũ — bỏ hết.
  void _onGroupChanged(String? groupId) {
    if (groupId == _selectedGroupId) return;
    final stale = [..._exactControllers.values, ..._percentControllers.values];
    setState(() {
      _selectedGroupId = groupId;
      _selectedPayerMemberId = null;
      _categoryId = null;
      _exactControllers.clear();
      _percentControllers.clear();
      _equalParticipants.clear();
      _participantsGroupId = null;
    });
    // Ô nhập cũ còn gắn controller tới hết khung hình này — hủy sau đó.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in stale) {
        c.dispose();
      }
    });
  }

  /// Sửa một khoản đã có trên máy chủ: khoản đã đồng bộ, hoặc gộp tay một xung đột.
  bool get _isEditing =>
      widget.expenseId != null || widget.conflictLocalId != null;

  bool get _canDelete =>
      widget.expenseId != null &&
      _changeBase != null &&
      _status != 'LOCKED' && // ĐT-08: khoản chờ/bị từ chối vẫn xoá được
      _changeBase!['createdByUserId'] ==
          ref.read(userProfileNotifierProvider).value?.id;

  String? get _queuedLocalId => widget.pendingLocalId ?? widget.deadLocalId;

  /// Máy mất mạng, hay máy chủ không với tới được dù máy vẫn có mạng — hai lý do khác
  /// nhau cùng đẩy thao tác vào hàng đợi, nhưng người dùng cần biết đúng chuyện gì.
  ConnectivityState get _connectivity => ref.read(connectivityStateProvider);

  @override
  Widget build(BuildContext context) {
    final lockedToGroup = widget.groupId != null;
    final page = pageColor(Theme.of(context).colorScheme);
    final canPop = Navigator.of(context).canPop();

    return Scaffold(
      backgroundColor: page,
      appBar: AppBar(
        backgroundColor: page,
        centerTitle: false,
        leading: canPop ? const CardBackButton() : null,
        leadingWidth: 56,
        titleSpacing: canPop ? 4 : 20,
        title: Text(
            _isEditing || _queuedLocalId != null
                ? 'Sửa khoản chi'
                : 'Thêm khoản chi',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
        actions: [
          if (_canDelete)
            IconButton(
              tooltip: 'Xóa khoản chi',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _deleteExpense,
            ),
        ],
      ),
      body: lockedToGroup
          ? AsyncValueView(
              value: ref.watch(_groupDetailForExpenseProvider(widget.groupId!)),
              onRetry: () => ref
                  .invalidate(_groupDetailForExpenseProvider(widget.groupId!)),
              loading: (context) => _formSkeleton(),
              data: (group) {
                if (group == null) return _groupMissing();
                // Máy chủ từ chối mọi ghi vào nhóm đã lưu trữ — đừng để người dùng nhập rồi mới hỏng ngầm.
                if (group.status == 'ARCHIVED') {
                  return const EmptyStateView(
                      message: 'Nhóm đã lưu trữ — không thêm hay sửa khoản chi được nữa',
                      icon: Icons.archive_outlined);
                }
                if (widget.expenseId != null) {
                  return AsyncValueView(
                    value: ref.watch(_editSourceProvider((
                      groupId: widget.groupId!,
                      expenseId: widget.expenseId!
                    ))),
                    loading: (context) => _formSkeleton(),
                    data: (source) {
                      if (source == null) {
                        return const EmptyStateView(
                            message:
                                'Không tìm thấy khoản chi trên máy. Cần có mạng để tải lại nhóm.',
                            icon: Icons.cloud_off_rounded);
                      }
                      if (!_prefilled) {
                        _changeBase = source.base;
                        _changeCurrent = source.current;
                        _pendingSplit =
                            source.op?.body['split'] as Map<String, dynamic>?;
                        _prefillFromChange(source.current,
                            split: _pendingSplit);
                        _status = source.status;
                        _prefilled = true;
                        // Nút Xóa trên AppBar phụ thuộc dữ liệu vừa nạp.
                        WidgetsBinding.instance
                            .addPostFrameCallback((_) => mounted ? setState(() {}) : null);
                      }
                      return _buildForm(context, group: group);
                    },
                  );
                }
                final conflictId =
                    widget.conflictLocalId ?? widget.compensateLocalId;
                if (conflictId != null) {
                  return AsyncValueView(
                    value: ref.watch(_queuedOpProvider(conflictId)),
                    loading: (context) => _formSkeleton(),
                    data: (op) {
                      final server = op?.conflict?.server;
                      if (op == null || server == null) {
                        return const EmptyStateView(
                            message: 'Xung đột này đã được xử lý');
                      }
                      if (!_prefilled) {
                        if (widget.compensateLocalId != null) {
                          _prefillCompensation(op.preview, server);
                        } else {
                          _changeBase = server;
                          _changeCurrent = op.preview;
                          _pendingSplit =
                              op.body['split'] as Map<String, dynamic>?;
                          _prefillFromChange(op.preview, split: _pendingSplit);
                          _status = server['status'] as String? ?? 'ACTIVE';
                        }
                        _prefilled = true;
                      }
                      return _buildForm(context, group: group);
                    },
                  );
                }
                final queuedId = _queuedLocalId;
                if (queuedId == null) {
                  return _buildForm(context, group: group);
                }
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
                    return _buildForm(context, group: group);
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

  /// Điền form từ request body đã xếp hàng — giữ được cả % gốc (khác `_prefillFromChange`).
  void _prefillFromBody(Map<String, dynamic> body) {
    _titleController.text = body['title'] as String;
    _descriptionController.text = body['description'] as String? ?? '';
    _amountController.text = body['amount'] as String;
    _selectedPayerMemberId = body['paidByMemberId'] as String;
    _spentAt = DateTime.parse(body['spentAt'] as String).toLocal();
    _existingReceiptUrl = body['receiptUrl'] as String?;
    _categoryId = body['category'] as String?;
    _prefillSplit(body['split'] as Map<String, dynamic>);
  }

  void _prefillSplit(Map<String, dynamic> split) {
    switch (split['kind']) {
      case 'EXACT' || 'SHARE': // SHARE cũ (đã bỏ khỏi giao diện) mở lại dạng số tiền cụ thể
        _splitMethod = SplitMethod.exact;
        (split[split['kind'] == 'SHARE' ? 'shares' : 'amounts'] as Map<String, dynamic>)
            .forEach((id, v) => _controllerFor(_exactControllers, id).text = v as String);
      case 'PERCENTAGE':
        _splitMethod = SplitMethod.percentage;
        (split['percents'] as Map<String, dynamic>).forEach((id, v) {
          final p = v as num;
          _controllerFor(_percentControllers, id).text =
              p == p.roundToDouble() ? '${p.toInt()}' : '$p';
        });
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
    // Chỉ có một nhóm thì chọn sẵn — không bắt người dùng mở dropdown chỉ để bấm đúng một dòng.
    final groupId = _selectedGroupId ?? (selectable.length == 1 ? selectable.first.id : null);

    // Form bên dưới tự có lề ngang — ô chọn nhóm cùng lề để thẳng hàng với các thẻ của form.
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _section([
              _label('Thuộc nhóm'),
              SafeDropdownFormField<String>(
                initialValue: groupId,
                decoration: _fieldDecoration(),
                hint: const Text('Chọn nhóm'),
                items: [
                  for (final g in selectable)
                    DropdownMenuItem(value: g.id, child: Text(g.name)),
                ],
                onChanged: _onGroupChanged,
              ),
            ]),
          ),
          if (groupId != null)
            Expanded(
              child: AsyncValueView(
                value: ref.watch(_groupDetailForExpenseProvider(groupId)),
                onRetry: () => ref.invalidate(_groupDetailForExpenseProvider(groupId)),
                loading: (context) => _formSkeleton(),
                data: (group) => group == null
                    ? _groupMissing()
                    : _buildForm(context, group: group),
              ),
            ),
        ],
    );
  }

  /// Điền form từ một `ExpenseChange` trong kho — chỉ chạy đúng 1 lần (canh bằng
  /// `_prefilled`). Dùng `split` gốc nếu thao tác đang chờ có giữ, vì máy chủ
  /// không lưu % gốc (giới hạn `currentSplitInput` ở backend).
  void _prefillFromChange(Map<String, dynamic> json,
      {Map<String, dynamic>? split}) {
    _titleController.text = json['title'] as String;
    _descriptionController.text = json['description'] as String? ?? '';
    _amountController.text = json['amount'] as String;
    _selectedPayerMemberId = json['paidByMemberId'] as String;
    _spentAt = DateTime.parse(json['spentAt'] as String).toLocal();
    _existingReceiptUrl = json['receiptUrl'] as String?;
    _categoryId = json['categoryId'] as String?;
    if (split != null && split.isNotEmpty) {
      _prefillSplit(split);
      return;
    }
    final shares = sharesOf(json);
    switch (json['splitType']) {
      // Phần chia đã lưu của SHARE cũ / PERCENTAGE cộng đúng bằng tổng → mở lại dạng EXACT.
      // PERCENTAGE: máy chủ không lưu % gốc; để trống ô % thì phần chia báo lỗi, khóa cả nút Lưu.
      case 'EXACT' || 'SHARE' || 'PERCENTAGE':
        _splitMethod = SplitMethod.exact;
        shares.forEach(
            (id, amount) => _controllerFor(_exactControllers, id).text = amount);
      default:
        _splitMethod = SplitMethod.equal;
        _equalParticipants.addAll(shares.keys);
    }
  }

  /// Khoản bù cho xung đột LOCKED: tiêu đề "Bù chênh lệch", người trả/người chịu theo bản
  /// của bạn, số tiền = phần chênh nếu dương (spec G3-8, Mục 7.3).
  void _prefillCompensation(
      Map<String, dynamic> mine, Map<String, dynamic> server) {
    _titleController.text = 'Bù chênh lệch: ${mine['title']}';
    _selectedPayerMemberId = mine['paidByMemberId'] as String;
    _splitMethod = SplitMethod.equal;
    _equalParticipants.addAll(sharesOf(mine).keys);
    final diff = BigInt.parse(mine['amount'] as String) -
        BigInt.parse(server['amount'] as String);
    if (diff > BigInt.zero) {
      _amountController.text = '$diff';
    } else {
      _descriptionController.text =
          'Bạn muốn giảm ${-diff} đ so với khoản đã khóa — hãy đổi người trả cho đúng chiều.';
    }
  }

  /// Gợi ý giá trị máy chủ dưới một trường khi gộp tay (spec G3-8, Mục 7.3).
  Widget _serverHint(String? serverText, String currentText, VoidCallback take) {
    if (widget.conflictLocalId == null ||
        serverText == null ||
        serverText == currentText) {
      return const SizedBox.shrink();
    }
    return Row(
      children: [
        Expanded(
          child: Text('Máy chủ: ${serverText.isEmpty ? '—' : serverText}',
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
        TextButton(
            onPressed: () => setState(take),
            child: const Text('Lấy giá trị này')),
      ],
    );
  }

  Widget _buildForm(BuildContext context, {required GroupDetail group}) {
    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    if (_selectedPayerMemberId == null) {
      final matches = group.members.where((m) => m.userId == myUserId);
      _selectedPayerMemberId = matches.isEmpty ? null : matches.first.id;
    }

    final isLocked = _isEditing && _status == 'LOCKED';
    // LOCKED ẩn hẳn phần số tiền/chia nên không tính preview — không có gì để
    // báo lỗi, và các ô nhập PERCENTAGE/SHARE để trống do không điền lại được
    // (xem `_prefillFromChange`) không được phép khóa nút Lưu ở chế độ này.
    final splitPreview = isLocked ? null : _currentPreview();
    final hasSplitError = splitPreview != null &&
        (splitPreview.error != null || splitPreview.shares == null);
    final connectivity = ref.watch(connectivityStateProvider);
    final offline = connectivity != ConnectivityState.online;

    final colorScheme = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _section([
          _label('Tên khoản chi',
              trailing: Text('${_titleController.text.length}/200',
                  style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant))),
          TextField(
            controller: _titleController,
            maxLength: 200, // MaxLength của DTO máy chủ
            decoration: _fieldDecoration(
              hintText: 'Ví dụ: Cà phê Túi Mơ To, Homestay...',
            ).copyWith(counterText: ''),
            onChanged: (_) => setState(() {}),
          ),
          _serverHint(_changeBase?['title'] as String?, _titleController.text,
              () => _titleController.text = _changeBase!['title'] as String),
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
            _label('Số tiền (VNĐ)'),
            TextField(
              key: const Key('expense-amount-field'),
              controller: _amountController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, _noLeadingZeros],
              decoration: _fieldDecoration(
                hintText: 'Ví dụ: 150000',
                // Gõ 1500000 khó đếm số 0 — đọc lại "= 1.500.000 đ" ngay bên dưới.
                helperText: _amountController.text.isEmpty
                    ? null
                    : '= ${formatVndForDisplay(_amountController.text)}',
                suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: tintColor(colorScheme),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('VNĐ',
                        style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: colorScheme.primary)),
                  ),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            _serverHint(_changeBase?['amount'] as String?, _amountController.text,
                () => _amountController.text = _changeBase!['amount'] as String),
          ],
          ]),
          if (!isLocked) ...[
          _section([
            _label('Người trả tiền'),
            SafeDropdownFormField<String>(
              initialValue: _selectedPayerMemberId,
              decoration: _fieldDecoration(),
              items: [
                for (var i = 0; i < group.members.length; i++)
                  DropdownMenuItem(
                    value: group.members[i].id,
                    // Ô dropdown đo mục theo chiều ngang vô hạn — Row phải co theo nội dung, không Flexible.
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _avatar(group.members[i].displayName, i, radius: 12),
                        const SizedBox(width: 10),
                        Text(group.members[i].displayName),
                      ],
                    ),
                  ),
              ],
              onChanged: (value) =>
                  setState(() => _selectedPayerMemberId = value),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Text('Thời điểm chi',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                ),
                TextButton.icon(
                  onPressed: () => _pickSpentAt(context),
                  style: TextButton.styleFrom(
                    backgroundColor: tintColor(colorScheme),
                    foregroundColor: colorScheme.onSurface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.3)),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  icon: Icon(Icons.calendar_today_rounded, size: 14, color: colorScheme.primary),
                  label: Text(_formatSpentAt(_spentAt)),
                ),
              ],
            ),
          ]),
          _section([
            _label('Phương thức chia'),
            _splitMethodSelector(colorScheme),
            const SizedBox(height: 8),
            _buildSplitInputs(group),
            const SizedBox(height: 8),
            _buildSplitSummary(group, splitPreview!),
          ]),
          ],
          _section([
          _label('Mô tả (không bắt buộc)'),
          TextField(
            key: const Key('expense-description-field'),
            controller: _descriptionController,
            maxLines: 3,
            maxLength: 1000,
            decoration: _fieldDecoration(
              hintText: 'Ghi chú thêm chi tiết cho khoản chi này...',
            ).copyWith(counterText: ''),
            onChanged: (_) => setState(() {}),
          ),
          _serverHint(
              (_changeBase?['description'] as String?) ?? '',
              _descriptionController.text,
              () => _descriptionController.text =
                  (_changeBase!['description'] as String?) ?? ''),
          _buildCategoryPicker(group),
          const SizedBox(height: 16),
          _label('Ảnh hóa đơn (không bắt buộc)'),
          if (_pickedReceipt != null)
            Stack(
              children: [
                GestureDetector(
                  onTap: () => showReceipt(context, MemoryImage(_pickedReceipt!.bytes)),
                  child: Image.memory(_pickedReceipt!.bytes,
                      height: 120, fit: BoxFit.cover, semanticLabel: _receiptThumbLabel),
                ),
                Positioned(
                  right: 0,
                  child: IconButton(
                    icon: Icon(Icons.close, color: Theme.of(context).colorScheme.error),
                    onPressed: () => setState(() => _pickedReceipt = null),
                  ),
                ),
              ],
            )
          else if (_existingReceiptUrl != null)
            Stack(
              children: [
                GestureDetector(
                  onTap: () => showReceipt(context, NetworkImage(_existingReceiptUrl!)),
                  child: Image.network(_existingReceiptUrl!,
                      height: 120,
                      fit: BoxFit.cover,
                      semanticLabel: _receiptThumbLabel,
                      // Ngoại tuyến / ảnh hỏng: ô giữ chỗ thay vì lỗi đỏ; chạm vẫn mở màn xem để thử tải lại.
                      errorBuilder: (context, error, stack) => const SizedBox(
                            width: 120,
                            height: 120,
                            child: Icon(Icons.broken_image_outlined, size: 40),
                          )),
                ),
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
          ]),
          const SizedBox(height: 8),
          if (_missingFields(isLocked) case final missing when missing.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Còn thiếu: ${missing.join(', ')}',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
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

  /// Chọn danh mục — sửa được cả khi khoản đã khóa. Thành viên chỉ thấy khi nhóm đã có danh mục; trưởng nhóm
  /// luôn thấy kèm nút quản lý, vì đây là chỗ duy nhất trong luồng nhập liệu cho biết tính năng này tồn tại.
  Widget _buildCategoryPicker(GroupDetail group) {
    final categories = ref.watch(groupCategoriesProvider(group.id)).value ?? const <ExpenseCategory>[];
    if (categories.isEmpty && !group.isOwner) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(
              child: Text('Danh mục (không bắt buộc)', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            if (group.isOwner)
              TextButton.icon(
                key: const Key('expense-category-manage'),
                onPressed: () => showExpenseCategoriesSheet(context, group.id),
                icon: const Icon(Icons.sell_outlined, size: 18),
                label: Text(categories.isEmpty ? 'Tạo danh mục' : 'Quản lý'),
              ),
          ],
        ),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 8),
          SafeDropdownFormField<String?>(
            key: const Key('expense-category-field'),
            initialValue: _categoryId,
            decoration: _fieldDecoration(),
            items: [
              const DropdownMenuItem(value: null, child: Text('Không có danh mục')),
              for (final c in categories) DropdownMenuItem(value: c.id, child: Text(c.name)),
            ],
            onChanged: (value) => setState(() => _categoryId = value),
          ),
        ],
      ],
    );
  }

  /// Trường bắt buộc còn trống — hiện ngay trên nút Lưu thay vì để nút xám mà không rõ vì sao.
  List<String> _missingFields(bool isLocked) => [
        if (_titleController.text.trim().isEmpty) 'tên khoản chi',
        if (!isLocked && _amountController.text.isEmpty) 'số tiền',
        if (!isLocked && _amountController.text == '0') 'số tiền lớn hơn 0',
      ];

  Future<void> _submit(GroupDetail group) async {
    final isLocked = _isEditing && _status == 'LOCKED';

    if (!isLocked) {
      // Máy chủ từ chối số tiền 0 — chặn ở đây, đừng để báo "Đã thêm" rồi mới hỏng ngầm.
      if (_amountController.text == '0') {
        ScaffoldMessenger.of(context).showSnackBarNow(
            const SnackBar(content: Text('Số tiền phải lớn hơn 0')));
        return;
      }
      final preview = _currentPreview();
      if (preview.error != null || preview.shares == null) {
        ScaffoldMessenger.of(context).showSnackBarNow(
          SnackBar(content: Text(preview.error ?? 'Kiểm tra lại phần chia')),
        );
        return;
      }
    }
    if (_selectedPayerMemberId == null ||
        _amountController.text.isEmpty ||
        _titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBarNow(
        const SnackBar(
            content: Text('Điền đủ tên khoản chi, số tiền và người trả tiền')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      String? receiptUrl;
      if (_pickedReceipt != null) {
        // Ảnh cần mạng ngay, khoản chi thì không (vào hàng đợi): báo riêng để người dùng
        // biết gỡ ảnh là lưu được, thay vì một câu lỗi chung như thể cả khoản chi hỏng.
        try {
          receiptUrl = await _uploadReceipt(_pickedReceipt!);
        } on Object catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(
                content: Text('Không tải được ảnh hóa đơn: ${userMessage(e)}. '
                    'Gỡ ảnh để lưu ngay, thêm ảnh sau khi có mạng.')));
          }
          return;
        }
      }

      if (!_isEditing) {
        await _saveToOutbox(group, receiptUrl ?? _existingReceiptUrl);
        return;
      }

      // Sửa khoản đã đồng bộ / gộp tay: cũng vào hàng đợi trước (spec G3-8, Mục 7.4).
      await _saveChange(group, receiptUrl);
    } on OutboxEditRejected catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBarNow(SnackBar(content: Text(e.message)));
      }
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(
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
  static String? _myMemberId(GroupDetail group, String myUserId) =>
      group.members.where((m) => m.userId == myUserId).map((m) => m.id).firstOrNull;

  Future<void> _saveToOutbox(GroupDetail group, String? receiptUrl) async {
    final myUserId = ref.read(userProfileNotifierProvider).value?.id;
    if (myUserId == null) {
      ScaffoldMessenger.of(context).showSnackBarNow(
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
      if (_categoryId != null) 'category': _categoryId,
      'split': buildSplitPayload(
        method: _splitMethod,
        participants: _equalParticipants.toList(),
        amounts: _exactControllers
            .map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
        percents: _percentControllers
            .map((k, c) => MapEntry(k, double.tryParse(c.text) ?? 0)),
      ),
    };
    final preview = <String, dynamic>{
      'title': title,
      'description': description.isEmpty ? null : description,
      'amount': _amountController.text,
      'paidByMemberId': _selectedPayerMemberId,
      'spentAt': spentAt,
      'categoryId': _categoryId,
      'shares': [
        for (final e in shares.entries)
          {'groupMemberId': e.key, 'amount': e.value},
      ],
      'status': approvalStatusFor(
          paidByMemberId: _selectedPayerMemberId!,
          shares: shares,
          creatorMemberId: _myMemberId(group, myUserId)),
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
    final message = _savedMessage(
        _queuedLocalId != null ? 'Đã lưu thay đổi' : 'Đã thêm khoản chi');
    ScaffoldMessenger.of(context)
        .showSnackBarNow(SnackBar(content: Text(message)));
    Navigator.of(context).pop();
  }

  String _savedMessage(String online) => switch (_connectivity) {
        ConnectivityState.deviceOffline => 'Đã lưu, sẽ đồng bộ khi có mạng',
        ConnectivityState.serverDown =>
          'Đã lưu, sẽ đồng bộ khi máy chủ phản hồi lại',
        ConnectivityState.online => online,
      };

  static const _splitTypes = {
    SplitMethod.equal: 'EQUAL',
    SplitMethod.exact: 'EXACT',
    SplitMethod.percentage: 'PERCENTAGE',
  };

  /// Sửa khoản đã đồng bộ / gộp tay: tính phần đổi so với gốc rồi xếp hàng (spec G3-8, Mục 7.4).
  Future<void> _saveChange(GroupDetail group, String? receiptUrl) async {
    final myUserId = ref.read(userProfileNotifierProvider).value?.id;
    if (myUserId == null) {
      ScaffoldMessenger.of(context).showSnackBarNow(
          const SnackBar(content: Text('Chưa tải được hồ sơ, thử lại sau')));
      return;
    }
    final base = _changeBase!;
    final current = _changeCurrent ?? base;
    final locked = _status == 'LOCKED';
    final ExpenseFormValues form = (
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      // Khoản đã khóa: phần tiền lấy từ bản đang chờ — giữ nguyên thay đổi cũ để
      // máy chủ báo xung đột, không bỏ im lặng.
      amount: locked ? current['amount'] as String : _amountController.text,
      paidByMemberId: locked
          ? current['paidByMemberId'] as String
          : _selectedPayerMemberId!,
      spentAt: locked
          ? current['spentAt'] as String
          : _spentAt.toUtc().toIso8601String(),
      receiptUrl: receiptUrl ?? _existingReceiptUrl,
      categoryId: _categoryId,
      splitType:
          locked ? current['splitType'] as String : _splitTypes[_splitMethod]!,
      split: locked
          ? (_pendingSplit ?? const <String, dynamic>{})
          : buildSplitPayload(
              method: _splitMethod,
              participants: _equalParticipants.toList(),
              amounts: _exactControllers
                  .map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
              percents: _percentControllers
                  .map((k, c) => MapEntry(k, double.tryParse(c.text) ?? 0)),
            ),
      shares: locked ? sharesOf(current) : _currentPreview().shares!,
    );
    final body = diffExpenseUpdate(base, form);
    if (body.isEmpty && widget.conflictLocalId == null) {
      ScaffoldMessenger.of(context).showSnackBarNow(
          const SnackBar(content: Text('Không có thay đổi nào')));
      Navigator.of(context).pop();
      return;
    }
    final preview = previewForUpdate(base, form, creatorMemberId: _myMemberId(group, myUserId));
    final outbox = ref.read(outboxStoreProvider);
    final now = ref.read(clockOffsetProvider).now();
    if (widget.conflictLocalId != null) {
      await outbox.rebase(widget.conflictLocalId!,
          server: base, body: body, preview: preview, clientTimestamp: now);
    } else {
      await outbox.enqueueUpdate(
          groupId: group.id,
          ownerUserId: myUserId,
          base: base,
          body: body,
          preview: preview,
          clientTimestamp: now);
    }
    unawaited(ref.read(outboxSenderProvider).flush());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBarNow(
        SnackBar(content: Text(_savedMessage('Đã lưu thay đổi'))));
    Navigator.of(context).pop();
  }

  Future<void> _deleteExpense() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa khoản chi này?'),
        content: const Text(
            'Khoản chi sẽ bị xóa khỏi nhóm và không còn tính vào số dư.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Xóa')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final myUserId = ref.read(userProfileNotifierProvider).value!.id;
    try {
      await ref.read(outboxStoreProvider).enqueueDelete(
          groupId: widget.groupId!,
          ownerUserId: myUserId,
          base: _changeBase!,
          clientTimestamp: ref.read(clockOffsetProvider).now());
    } on OutboxEditRejected catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBarNow(SnackBar(content: Text(e.message)));
      }
      return;
    }
    unawaited(ref.read(outboxSenderProvider).flush());
    if (!mounted) return;
    final message = _connectivity == ConnectivityState.online
        ? 'Đã xóa khoản chi'
        : 'Đã lưu, sẽ xóa khi có mạng';
    ScaffoldMessenger.of(context)
        .showSnackBarNow(SnackBar(content: Text(message)));
    Navigator.of(context).pop();
  }

  /// Bước 1 của luồng lưu (Mục 5 spec): upload trước, lỗi thì dừng lại —
  /// không gọi tạo khoản chi nếu ảnh không lên được.
  Future<String> _uploadReceipt(({String name, Uint8List bytes}) file) async {
    final dio = ref.read(dioProvider);
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(file.bytes, filename: file.name),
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

  /// Trần của máy chủ cho `/upload/image`; kiểm ngay lúc chọn để báo đúng lý do.
  static const _maxReceiptBytes = 5 * 1024 * 1024;

  /// Chỉ chọn ảnh cục bộ — KHÔNG upload ở đây. Upload trễ tới lúc bấm Lưu
  /// (Task 8), để không sinh ảnh mồ côi trên Cloudinary nếu người dùng
  /// chọn ảnh rồi không lưu khoản chi.
  Future<void> _pickReceiptImage() async {
    final picker = ImagePicker();
    final file =
        await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.length > _maxReceiptBytes) {
      ScaffoldMessenger.of(context).showSnackBarNow(
          const SnackBar(content: Text('Ảnh vượt quá giới hạn 5MB, chọn ảnh khác')));
      return;
    }
    setState(() => _pickedReceipt = (name: file.name, bytes: bytes));
  }

  String _splitMethodLabel(SplitMethod method) => switch (method) {
        SplitMethod.equal => 'Chia đều',
        SplitMethod.percentage => 'Phần trăm',
        SplitMethod.exact => 'Tùy chỉnh',
      };

  /// Một khối thẻ trắng của form.
  Widget _section(List<Widget> children) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: cardDecoration(Theme.of(context).colorScheme),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  /// Nhãn trường; [trailing] nằm sát phải (vd. bộ đếm ký tự).
  Widget _label(String text, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(text,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            ),
            if (trailing != null) trailing,
          ],
        ),
      );

  /// Ô nhập nền xám nhạt, không viền; viền màu chủ đạo khi đang gõ.
  InputDecoration _fieldDecoration({String? hintText, String? helperText, Widget? suffixIcon}) {
    final scheme = Theme.of(context).colorScheme;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color),
        );
    return InputDecoration(
      hintText: hintText,
      helperText: helperText,
      hintStyle: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.7), fontSize: 13),
      filled: true,
      fillColor: pageColor(scheme),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: border(Colors.transparent),
      enabledBorder: border(Colors.transparent),
      focusedBorder: border(scheme.primary),
      suffixIcon: suffixIcon,
      suffixIconConstraints: const BoxConstraints(minHeight: 0, minWidth: 0),
    );
  }

  Widget _avatar(String name, int index, {double radius = 16}) {
    final (bg, fg) = avatarColors(index);
    return CircleAvatar(
      radius: radius,
      backgroundColor: bg,
      foregroundColor: fg,
      child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: radius * 0.85)),
    );
  }

  /// Chọn phương thức chia dạng phân đoạn: rãnh xám, ô đang chọn trắng nổi lên kèm dấu tích.
  Widget _splitMethodSelector(ColorScheme scheme) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            for (final method in SplitMethod.values)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: _splitMethod == method,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _splitMethod = method),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: _splitMethod == method
                          ? BoxDecoration(
                              color: cardColor(scheme),
                              borderRadius: BorderRadius.circular(9),
                              boxShadow: [
                                BoxShadow(
                                    color: scheme.shadow.withValues(alpha: 0.08),
                                    blurRadius: 4,
                                    offset: const Offset(0, 1)),
                              ],
                            )
                          : null,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (_splitMethod == method) ...[
                            Icon(Icons.check_rounded, size: 14, color: scheme.primary),
                            const SizedBox(width: 4),
                          ],
                          Flexible(
                            child: Text(
                              _splitMethodLabel(method),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: _splitMethod == method ? FontWeight.w700 : FontWeight.w500,
                                color: _splitMethod == method ? scheme.primary : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _buildSplitInputs(GroupDetail group) {
    switch (_splitMethod) {
      case SplitMethod.equal:
        // Mặc định "cả nhóm" đúng một lần cho mỗi nhóm: không tick lại khi người dùng bỏ chọn hết,
        // và đổi nhóm thì thay hẳn danh sách (không để sót id thành viên nhóm cũ).
        if (_participantsGroupId != group.id) {
          if (_participantsGroupId != null || _equalParticipants.isEmpty) {
            _equalParticipants
              ..clear()
              ..addAll(group.members.map((m) => m.id));
          }
          _participantsGroupId = group.id;
        }
        final allSelected = _equalParticipants.length == group.members.length;
        return Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('toggle-all-participants'),
                onPressed: () => setState(() {
                  if (allSelected) {
                    _equalParticipants.clear();
                  } else {
                    _equalParticipants.addAll(group.members.map((m) => m.id));
                  }
                }),
                child: Text(allSelected ? 'Bỏ chọn tất cả' : 'Chọn tất cả'),
              ),
            ),
            for (final (i, m) in group.members.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                // Material riêng: tileColor/hiệu ứng chạm của ListTile vẽ lên Material gần nhất, không phải thẻ trắng.
                child: Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                  secondary: _avatar(m.displayName, i),
                  title: Text(m.displayName,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  tileColor: pageColor(Theme.of(context).colorScheme),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  visualDensity: VisualDensity.compact,
                  value: _equalParticipants.contains(m.id),
                  onChanged: (checked) => setState(() {
                    if (checked == true) {
                      _equalParticipants.add(m.id);
                    } else {
                      _equalParticipants.remove(m.id);
                    }
                  }),
                ),
                ),
              ),
          ],
        );
      case SplitMethod.exact:
        return Column(
          children: [
            for (final (i, m) in group.members.indexed)
              _amountRow(m.displayName, i,
                  _controllerFor(_exactControllers, m.id)),
          ],
        );
      case SplitMethod.percentage:
        return Column(
          children: [
            for (final (i, m) in group.members.indexed)
              _percentRow(m.displayName, i,
                  _controllerFor(_percentControllers, m.id)),
          ],
        );
    }
  }

  TextEditingController _controllerFor(
      Map<String, TextEditingController> pool, String memberId) {
    return pool.putIfAbsent(memberId, () => TextEditingController());
  }

  Widget _amountRow(String name, int index, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          _avatar(name, index),
          const SizedBox(width: 10),
          Expanded(child: Text(name, overflow: TextOverflow.ellipsis)),
          SizedBox(
            width: 120,
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, _noLeadingZeros],
              decoration: _fieldDecoration().copyWith(isDense: true),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    );
  }

  Widget _percentRow(String name, int index, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          _avatar(name, index),
          const SizedBox(width: 10),
          Expanded(child: Text(name, overflow: TextOverflow.ellipsis)),
          SizedBox(
            width: 90,
            child: TextField(
              controller: controller,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))
              ],
              decoration: _fieldDecoration().copyWith(isDense: true, suffixText: '%'),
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
      return Text(preview.error!, style: TextStyle(color: Theme.of(context).colorScheme.error));
    }
    final shares = preview.shares;
    if (shares == null) return const SizedBox.shrink();

    final orderedIds = switch (_splitMethod) {
      SplitMethod.equal => _equalParticipants.toList(),
      SplitMethod.exact => _exactControllers.keys.toList(),
      SplitMethod.percentage => _percentControllers.keys.toList(),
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
    // Không cho chọn tương lai; khoản cũ lỡ có ngày tương lai thì mở lịch ở hôm nay
    // (initialDate vượt lastDate là assert).
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _spentAt.isAfter(now) ? now : _spentAt,
      firstDate: DateTime(2020),
      lastDate: now,
    );
    if (date == null || !context.mounted) return;

    final time = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_spentAt));
    if (time == null || !mounted) return;

    final picked =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      // Chọn hôm nay nhưng giờ chưa tới → lấy giờ hiện tại.
      _spentAt = picked.isAfter(DateTime.now()) ? DateTime.now() : picked;
    });
  }

  String _formatSpentAt(DateTime value) {
    final h = value.hour.toString().padLeft(2, '0');
    final m = value.minute.toString().padLeft(2, '0');
    return '${value.day}/${value.month}/${value.year} $h:$m';
  }
}
