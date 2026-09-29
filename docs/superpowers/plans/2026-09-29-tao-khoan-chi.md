# Màn hình tạo khoản chi — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Xây màn hình "Thêm khoản chi mới" trong ứng dụng Flutter, gọi `POST /groups/:id/expenses` (đã có sẵn ở backend), với 4 kiểu chia (Chia đều, Phần trăm, Tùy chỉnh, Theo suất), reachable từ 3 điểm vào.

**Architecture:** Một route `/expenses/new` (tham số query `groupId` tùy chọn), ngoài `ShellRoute` (giống route `/admin`). Logic chia tiền thuần (`buildSplitPayload`, `roundingNoteFor`) tách riêng khỏi widget để test được độc lập bằng `flutter test`. Ảnh hóa đơn chỉ upload lúc bấm Lưu, không upload ngay lúc chọn.

**Tech Stack:** Flutter, flutter_riverpod (Provider/ConsumerStatefulWidget), go_router, dio, image_picker — toàn bộ đã là dependency có sẵn, không thêm gói mới.

**Spec:** [docs/superpowers/specs/2026-09-29-tao-khoan-chi-design.md](../specs/2026-09-29-tao-khoan-chi-design.md)

## Global Constraints

- Route: `/expenses/new`, query param optional `groupId`. Đăng ký ngoài `ShellRoute` (có nút quay lại, không có bottom nav) — giống cách route `/admin` đang đăng ký trong `mobile/lib/core/router/app_router.dart`.
- 4 giá trị `kind` gửi lên backend: `'EQUAL'`, `'EXACT'`, `'PERCENTAGE'`, `'SHARE'` (chuỗi hoa, đúng `SplitTypeDto` phía backend).
- Không gửi trường `category` (chưa có API liệt kê danh mục — ngoài phạm vi).
- Ảnh hóa đơn: chọn ảnh chỉ lưu `XFile` cục bộ; chỉ gọi `POST /upload/image` khi bấm **Lưu khoản chi**, upload xong mới gọi `POST /groups/:id/expenses`. Upload lỗi thì dừng, không tạo khoản chi.
- Không thêm package Flutter mới — dùng lại `image_picker` (đã có ở `pubspec.yaml`), `go_router`, `dio`.
- Không đụng vào tab **Số dư** của `group_detail_screen.dart` (vẫn giữ `Center(child: Text('Sắp ra mắt'))`).
- Sau khi tạo thành công: `ref.invalidate` cả `_groupDetailProvider` và `_ledgerProvider` ở màn chi tiết nhóm (khoản chi mới tự hiện ở tab Nhật ký nhờ backend đã ghi `EXPENSE_CREATED`, không cần code gì thêm cho việc đó).

---

### Task 1: `ExpensesService` — gọi API tạo khoản chi

**Files:**
- Create: `mobile/lib/features/expenses/data/expenses_service.dart`

**Interfaces:**
- Produces: `class ExpensesService { Future<void> createExpense(String groupId, Map<String, dynamic> body) }`, `final expensesServiceProvider = Provider<ExpensesService>(...)`

- [ ] **Step 1: Viết `ExpensesService`**

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

/// Gọi API tạo khoản chi (`POST /groups/:id/expenses`).
class ExpensesService {
  ExpensesService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// [body] đã đúng shape `CreateExpenseDto` phía backend — dựng bằng
  /// `buildSplitPayload()` cho phần `split`, xem `domain/split_method.dart`.
  Future<void> createExpense(String groupId, Map<String, dynamic> body) async {
    await _dio.post<void>('/groups/$groupId/expenses', data: body);
  }
}

final expensesServiceProvider = Provider<ExpensesService>((ref) {
  return ExpensesService(dio: ref.watch(dioProvider));
});
```

- [ ] **Step 2: Kiểm tra biên dịch**

Run: `flutter analyze lib/features/expenses/data/expenses_service.dart`
Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
git add mobile/lib/features/expenses/data/expenses_service.dart
git commit -m "feat(expenses): add ExpensesService.createExpense"
```

---

### Task 2: `buildSplitPayload` + `toSplitInput` — dựng payload & preview thuần

**Files:**
- Create: `mobile/lib/features/expenses/domain/split_method.dart`
- Test: `mobile/test/features/expenses/split_method_test.dart`

**Interfaces:**
- Produces:
  - `enum SplitMethod { equal, exact, percentage, share }`
  - `Map<String, dynamic> buildSplitPayload({required SplitMethod method, List<String> participants = const [], Map<String, String> amounts = const {}, Map<String, double> percents = const {}, Map<String, int> shares = const {}})`
  - `SplitInput toSplitInput({required SplitMethod method, List<String> participants = const [], Map<String, String> amounts = const {}, Map<String, double> percents = const {}, Map<String, int> shares = const {}})` (dùng `SplitInput`/`EqualSplit`/`ExactSplit`/`PercentageSplit`/`SharesSplit` từ `core/money/money.dart`)

- [ ] **Step 1: Viết test trước (thất bại)**

```dart
// mobile/test/features/expenses/split_method_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/money/money.dart';
import 'package:mobile/features/expenses/domain/split_method.dart';

void main() {
  group('buildSplitPayload', () {
    test('EQUAL: gửi participants đúng danh sách đã chọn', () {
      final payload = buildSplitPayload(
        method: SplitMethod.equal,
        participants: ['m1', 'm2', 'm3'],
      );
      expect(payload, {'kind': 'EQUAL', 'participants': ['m1', 'm2', 'm3']});
    });

    test('EXACT: gửi amounts đúng map string', () {
      final payload = buildSplitPayload(
        method: SplitMethod.exact,
        amounts: {'m1': '50000', 'm2': '70000'},
      );
      expect(payload, {'kind': 'EXACT', 'amounts': {'m1': '50000', 'm2': '70000'}});
    });

    test('PERCENTAGE: gửi percents đúng map double', () {
      final payload = buildSplitPayload(
        method: SplitMethod.percentage,
        percents: {'m1': 60, 'm2': 40},
      );
      expect(payload, {'kind': 'PERCENTAGE', 'percents': {'m1': 60, 'm2': 40}});
    });

    test('SHARE: gửi shares đúng map int', () {
      final payload = buildSplitPayload(
        method: SplitMethod.share,
        shares: {'m1': 2, 'm2': 3},
      );
      expect(payload, {'kind': 'SHARE', 'shares': {'m1': 2, 'm2': 3}});
    });
  });

  group('toSplitInput', () {
    test('EQUAL: dựng đúng EqualSplit để tính preview bằng computeShares', () {
      final input = toSplitInput(method: SplitMethod.equal, participants: ['m1', 'm2', 'm3']);
      final result = computeShares('100000', 'm1', input);
      expect(result, {'m1': '33334', 'm2': '33333', 'm3': '33333'});
    });

    test('EQUAL trả hộ: payer không trong danh sách, phần dư dồn người đầu (QT-04)', () {
      final input = toSplitInput(method: SplitMethod.equal, participants: ['m2', 'm3', 'm4']);
      final result = computeShares('100000', 'm1', input);
      expect(result, {'m2': '33334', 'm3': '33333', 'm4': '33333'});
    });
  });
}
```

- [ ] **Step 2: Chạy test, xác nhận thất bại**

Run: `flutter test test/features/expenses/split_method_test.dart`
Expected: FAIL — không tìm thấy file `lib/features/expenses/domain/split_method.dart`

- [ ] **Step 3: Viết `split_method.dart`**

```dart
import '../../../core/money/money.dart';

/// 4 kiểu chia backend hỗ trợ (Mục 6.4 đặc tả) — nút "Theo suất" (share) là
/// kiểu duy nhất mobile chưa từng có giao diện trước lần này.
enum SplitMethod { equal, exact, percentage, share }

/// Dựng phần `split` của `CreateExpenseDto` — dùng để gửi lên backend.
/// Hàm thuần, không phụ thuộc widget, test độc lập được.
Map<String, dynamic> buildSplitPayload({
  required SplitMethod method,
  List<String> participants = const [],
  Map<String, String> amounts = const {},
  Map<String, double> percents = const {},
  Map<String, int> shares = const {},
}) {
  switch (method) {
    case SplitMethod.equal:
      return {'kind': 'EQUAL', 'participants': participants};
    case SplitMethod.exact:
      return {'kind': 'EXACT', 'amounts': amounts};
    case SplitMethod.percentage:
      return {'kind': 'PERCENTAGE', 'percents': percents};
    case SplitMethod.share:
      return {'kind': 'SHARE', 'shares': shares};
  }
}

/// Dựng `SplitInput` (kiểu của `computeShares` trong `core/money/money.dart`)
/// từ cùng một bộ giá trị UI đã nhập, để tính xem trước phần chia trên máy
/// trước khi gọi API — không cần gọi lại backend để biết trước kết quả.
SplitInput toSplitInput({
  required SplitMethod method,
  List<String> participants = const [],
  Map<String, String> amounts = const {},
  Map<String, double> percents = const {},
  Map<String, int> shares = const {},
}) {
  switch (method) {
    case SplitMethod.equal:
      return EqualSplit(participants);
    case SplitMethod.exact:
      return ExactSplit(amounts);
    case SplitMethod.percentage:
      return PercentageSplit(percents);
    case SplitMethod.share:
      return SharesSplit(shares);
  }
}
```

- [ ] **Step 4: Chạy lại test, xác nhận qua**

Run: `flutter test test/features/expenses/split_method_test.dart`
Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add mobile/lib/features/expenses/domain/split_method.dart mobile/test/features/expenses/split_method_test.dart
git commit -m "feat(expenses): add SplitMethod, buildSplitPayload, toSplitInput"
```

---

### Task 3: `roundingNoteFor` — chú thích 1 đồng lẻ khi trả hộ

**Files:**
- Modify: `mobile/lib/features/expenses/domain/split_method.dart`
- Modify: `mobile/test/features/expenses/split_method_test.dart`

**Interfaces:**
- Consumes: `SplitMethod` (Task 2)
- Produces: `String? roundingNoteFor({required SplitMethod method, required String payerId, required List<String> orderedParticipantIds, required Map<String, String> computedShares, required String totalAmount})`

- [ ] **Step 1: Viết test trước (thất bại)**

```dart
// Thêm vào cuối mobile/test/features/expenses/split_method_test.dart
group('roundingNoteFor', () {
  test('EQUAL, payer không trong danh sách, có phần dư → có chú thích cho người đầu', () {
    final shares = {'m2': '33334', 'm3': '33333', 'm4': '33333'};
    final note = roundingNoteFor(
      method: SplitMethod.equal,
      payerId: 'm1',
      orderedParticipantIds: ['m2', 'm3', 'm4'],
      computedShares: shares,
      totalAmount: '100000',
    );
    expect(note, isNotNull);
    expect(note, contains('1'));
  });

  test('EQUAL, payer không trong danh sách, chia hết → không có chú thích', () {
    final shares = {'m2': '45000', 'm3': '45000'};
    final note = roundingNoteFor(
      method: SplitMethod.equal,
      payerId: 'm1',
      orderedParticipantIds: ['m2', 'm3'],
      computedShares: shares,
      totalAmount: '90000',
    );
    expect(note, isNull);
  });

  test('EQUAL, payer nằm trong danh sách → không cần chú thích (đúng quy tắc gốc)', () {
    final shares = {'m1': '33334', 'm2': '33333', 'm3': '33333'};
    final note = roundingNoteFor(
      method: SplitMethod.equal,
      payerId: 'm1',
      orderedParticipantIds: ['m1', 'm2', 'm3'],
      computedShares: shares,
      totalAmount: '100000',
    );
    expect(note, isNull);
  });

  test('EXACT → luôn null, người dùng tự gõ số tiền, không có khái niệm làm tròn', () {
    final note = roundingNoteFor(
      method: SplitMethod.exact,
      payerId: 'm1',
      orderedParticipantIds: ['m2', 'm3'],
      computedShares: {'m2': '50000', 'm3': '50000'},
      totalAmount: '100000',
    );
    expect(note, isNull);
  });
});
```

- [ ] **Step 2: Chạy test, xác nhận thất bại**

Run: `flutter test test/features/expenses/split_method_test.dart`
Expected: FAIL — `roundingNoteFor` không tồn tại

- [ ] **Step 3: Viết `roundingNoteFor`**

```dart
// Thêm vào cuối mobile/lib/features/expenses/domain/split_method.dart

/// Chú thích "gồm N đ chênh lệch làm tròn" khi người trả tiền không nằm
/// trong danh sách chia (trả hộ) và người đầu tiên trong danh sách phải
/// gánh thêm phần dư — theo Mục 6.3 (bản cập nhật) của đặc tả gốc. Trả
/// null nếu không cần chú thích.
///
/// ponytail: chỉ xử lý kiểu EQUAL — đây là kiểu duy nhất có một mức "chia
/// đều lý thuyết" (total ~/ count) rõ ràng để so sánh mà không phải chép
/// lại toàn bộ thuật toán phân bổ của PERCENTAGE/SHARE. Muốn mở rộng cho
/// hai kiểu đó thì tính thêm "phần lý tưởng chưa làm tròn" riêng cho từng
/// kiểu rồi so sánh tương tự.
String? roundingNoteFor({
  required SplitMethod method,
  required String payerId,
  required List<String> orderedParticipantIds,
  required Map<String, String> computedShares,
  required String totalAmount,
}) {
  if (method != SplitMethod.equal) return null;
  if (orderedParticipantIds.isEmpty || orderedParticipantIds.contains(payerId)) {
    return null;
  }

  final recipientId = orderedParticipantIds.first;
  final total = parseMoney(totalAmount);
  final idealShare = total ~/ BigInt.from(orderedParticipantIds.length);
  final actualShare = parseMoney(computedShares[recipientId] ?? '0');

  if (actualShare <= idealShare) return null;

  final diff = actualShare - idealShare;
  return 'gồm ${formatMoney(diff)}đ chênh lệch làm tròn';
}
```

Thêm `import 'dart:core';` không cần (BigInt là core); đảm bảo `parseMoney`/`formatMoney` đã export từ `core/money/money.dart` (đã import ở đầu file từ Task 2).

- [ ] **Step 4: Chạy lại test, xác nhận qua**

Run: `flutter test test/features/expenses/split_method_test.dart`
Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add mobile/lib/features/expenses/domain/split_method.dart mobile/test/features/expenses/split_method_test.dart
git commit -m "feat(expenses): add roundingNoteFor for payer-not-in-split case"
```

---

### Task 4: Đăng ký route `/expenses/new`

**Files:**
- Modify: `mobile/lib/core/router/app_router.dart`

**Interfaces:**
- Consumes: `CreateExpenseScreen` (Task 5 tạo ra — route trỏ tới nó trước, file thật viết ở Task 5; nếu chạy `flutter analyze` ở task này trước khi có Task 5 sẽ báo thiếu file, đó là thứ tự dự kiến, không phải lỗi)
- Produces: `AppRoute.createExpense = '/expenses/new'`

- [ ] **Step 1: Thêm hằng số route**

Sửa `mobile/lib/core/router/app_router.dart`, trong `class AppRoute`:

```dart
  static const String admin = '/admin';
  static const String createExpense = '/expenses/new';
```

- [ ] **Step 2: Thêm import và route**

Thêm import ở đầu file:

```dart
import '../../features/expenses/presentation/create_expense_screen.dart';
```

Thêm route ngay dưới route `/admin` (trước dòng `// >>> Các route của từng tính năng...`):

```dart
      // ── Tạo khoản chi (ngoài shell, có nút quay lại) ──
      // groupId tùy chọn: có sẵn khi mở từ trong một nhóm cụ thể (nút "Thêm
      // khoản chi" / FAB), không có khi mở từ nút "Thêm chi tiêu" ở Trang chủ
      // (người dùng tự chọn nhóm trong form).
      GoRoute(
        path: AppRoute.createExpense,
        name: 'create-expense',
        builder: (context, state) => CreateExpenseScreen(
          groupId: state.uri.queryParameters['groupId'],
        ),
      ),
```

- [ ] **Step 3: Commit (gộp cùng Task 5 vì route phụ thuộc file chưa tồn tại)**

Không commit riêng — gộp vào commit của Task 5.

---

### Task 5: `CreateExpenseScreen` — khung màn hình, tải dữ liệu nhóm/thành viên

**Files:**
- Create: `mobile/lib/features/expenses/presentation/create_expense_screen.dart`

**Interfaces:**
- Consumes:
  - `GroupsService.listMyGroups()`, `GroupsService.getDetail(groupId)`, `GroupSummary`, `GroupDetail`, `GroupMember` từ `../../groups/data/groups_service.dart`
  - `userProfileNotifierProvider` từ `../../profile/presentation/user_profile_notifier.dart` (lấy `id` người dùng hiện tại để mặc định người trả)
  - `AsyncValueView` từ `../../../core/widgets/async_value_view.dart`
- Produces: `class CreateExpenseScreen extends ConsumerStatefulWidget { const CreateExpenseScreen({this.groupId, super.key}); final String? groupId; }`

- [ ] **Step 1: Viết khung màn hình (chưa có phần chia, chưa gọi API lưu)**

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/async_value_view.dart';
import '../../groups/data/groups_service.dart';
import '../../profile/presentation/user_profile_notifier.dart';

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
  final _descriptionController = TextEditingController();
  final _amountController = TextEditingController();

  String? _selectedGroupId;
  String? _selectedPayerMemberId;
  DateTime _spentAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _selectedGroupId = widget.groupId;
  }

  @override
  void dispose() {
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
              data: (group) => _buildForm(context, group: group, groupPicker: null),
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
                data: (group) => _buildForm(context, group: group, groupPicker: null),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildForm(BuildContext context, {required GroupDetail group, required Widget? groupPicker}) {
    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    _selectedPayerMemberId ??= group.members
        .where((m) => m.userId == myUserId)
        .map((m) => m.id)
        .firstOrNull;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Tên khoản chi', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _descriptionController,
            decoration: const InputDecoration(
              hintText: 'Ví dụ: Cà phê Túi Mơ To, Homestay...',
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
          // Phần chia (Task 6), ảnh hóa đơn (Task 7), nút Lưu (Task 8) thêm ở
          // các task sau — chưa có ở bước này.
        ],
      ),
    );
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
```

Ghi chú: `.firstOrNull` cần `package:collection` — kiểm tra `pubspec.yaml` đã có `collection` chưa (NestJS/Flutter core thường có sẵn qua `flutter_riverpod`); nếu `flutter analyze` báo thiếu, thay bằng:
```dart
final matches = group.members.where((m) => m.userId == myUserId);
_selectedPayerMemberId ??= matches.isEmpty ? null : matches.first.id;
```

- [ ] **Step 2: Kiểm tra biên dịch toàn bộ**

Run: `flutter analyze`
Expected: `No issues found!` (bao gồm cả route đã thêm ở Task 4)

- [ ] **Step 3: Kiểm tra thủ công**

Run: `flutter run -d chrome`
- Đăng nhập, vào một nhóm bất kỳ có sẵn dữ liệu thật.
- Tạm thời gõ thẳng URL `/expenses/new?groupId=<id nhóm đó>` vào thanh địa chỉ Chrome (vì các nút chưa nối tới màn này — nối ở Task 9) để xác nhận: tiêu đề "Thêm khoản chi", tải được danh sách thành viên, dropdown Người trả tiền mặc định đúng là mình, đổi được ngày giờ.
- Gõ `/expenses/new` (không kèm `groupId`) để xác nhận dropdown chọn nhóm hiện ra và tải được form sau khi chọn.

- [ ] **Step 4: Commit (gộp cả Task 4)**

```bash
git add mobile/lib/core/router/app_router.dart mobile/lib/features/expenses/presentation/create_expense_screen.dart
git commit -m "feat(expenses): scaffold CreateExpenseScreen with group/payer/date fields"
```

---

### Task 6: Giao diện 4 phương thức chia + xem trước

**Files:**
- Modify: `mobile/lib/features/expenses/presentation/create_expense_screen.dart`

**Interfaces:**
- Consumes: `SplitMethod`, `buildSplitPayload`, `toSplitInput`, `roundingNoteFor` (Task 2, 3), `computeShares`/`SplitValidationError` từ `core/money/money.dart`
- Produces: state nội bộ `_splitMethod`, `_equalParticipants`, `_exactAmounts`, `_percentAmounts`, `_shareAmounts`, hàm `_currentSplitError()` và `_currentPreview()` dùng lại ở Task 8 (nút Lưu)

- [ ] **Step 1: Thêm state và import**

Thêm import vào đầu file:
```dart
import '../../../core/money/money.dart';
import '../domain/split_method.dart';
```

Thêm field vào `_CreateExpenseScreenState`:
```dart
  SplitMethod _splitMethod = SplitMethod.equal;
  final Set<String> _equalParticipants = {};
  final Map<String, TextEditingController> _exactControllers = {};
  final Map<String, TextEditingController> _percentControllers = {};
  final Map<String, TextEditingController> _shareControllers = {};
```

- [ ] **Step 2: Thêm widget chọn phương thức + 4 khối nhập, chèn vào `_buildForm` ngay dưới khối "Thời điểm chi"**

```dart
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
```

Thêm các hàm hỗ trợ vào cuối class (trước dấu `}` cuối):

```dart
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in shares.entries)
          Text(
            '${_memberName(group, entry.key)}: ${entry.value}đ'
            '${note != null && entry.key == orderedIds.firstOrNull ? ' ($note)' : ''}',
          ),
      ],
    );
  }

  String _memberName(GroupDetail group, String memberId) {
    final matches = group.members.where((m) => m.id == memberId);
    return matches.isEmpty ? memberId : matches.first.displayName;
  }
```

Ghi chú: nếu `firstOrNull` (dùng ở `orderedIds.firstOrNull`) báo lỗi biên dịch vì thiếu `package:collection`, thay bằng `(orderedIds.isEmpty ? null : orderedIds.first)`.

- [ ] **Step 3: Kiểm tra biên dịch**

Run: `flutter analyze`
Expected: `No issues found!`

- [ ] **Step 4: Kiểm tra thủ công**

Run: `flutter run -d chrome`, vào `/expenses/new?groupId=<id>`:
- Bấm qua cả 4 nút phương thức chia, xác nhận đúng danh sách thành viên hiện ra cho từng kiểu.
- Kiểu Phần trăm: gõ tổng khác 100% → thấy dòng lỗi đỏ. Gõ đúng 100% → thấy xem trước đúng số tiền từng người.
- Kiểu Chia đều: bỏ chọn người trả tiền khỏi danh sách tham gia → xác nhận dòng chú thích "gồm 1đ chênh lệch làm tròn" hiện đúng ở người đầu tiên trong danh sách.

- [ ] **Step 5: Commit**

```bash
git add mobile/lib/features/expenses/presentation/create_expense_screen.dart
git commit -m "feat(expenses): add 4 split method inputs with live preview"
```

---

### Task 7: Ảnh hóa đơn (chọn cục bộ, chưa upload)

**Files:**
- Modify: `mobile/lib/features/expenses/presentation/create_expense_screen.dart`
- Modify: `mobile/pubspec.yaml` (xác nhận `image_picker` đã có — không cần thêm, chỉ kiểm tra)

**Interfaces:**
- Produces: state `_pickedReceipt` (`XFile?`), hàm `_pickReceiptImage()`

- [ ] **Step 1: Kiểm tra `image_picker` đã có trong `pubspec.yaml`**

Run: `grep image_picker mobile/pubspec.yaml`
Expected: có dòng `image_picker: ^1.1.2` — không cần `flutter pub add`.

- [ ] **Step 2: Thêm import, state và UI chọn ảnh**

Thêm import:
```dart
import 'dart:io';
import 'package:image_picker/image_picker.dart';
```

Thêm field:
```dart
  XFile? _pickedReceipt;
```

Thêm vào `_buildForm`, ngay dưới `_buildSplitSummary(group)`:
```dart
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
```

Thêm hàm:
```dart
  /// Chỉ chọn ảnh cục bộ — KHÔNG upload ở đây. Upload trễ tới lúc bấm Lưu
  /// (Task 8), để không sinh ảnh mồ côi trên Cloudinary nếu người dùng
  /// chọn ảnh rồi không lưu khoản chi.
  Future<void> _pickReceiptImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (file == null) return;
    setState(() => _pickedReceipt = file);
  }
```

- [ ] **Step 2: Kiểm tra biên dịch**

Run: `flutter analyze`
Expected: `No issues found!`

- [ ] **Step 3: Kiểm tra thủ công**

Run: `flutter run -d chrome`, vào form, bấm **Chọn ảnh**, xác nhận thumbnail hiện ra và nút **x** xóa được ảnh đã chọn — chưa có request mạng nào xảy ra lúc này (mở tab Network của DevTools xác nhận không có request `/upload/image`).

- [ ] **Step 4: Commit**

```bash
git add mobile/lib/features/expenses/presentation/create_expense_screen.dart
git commit -m "feat(expenses): pick receipt image locally, defer upload"
```

---

### Task 8: Nút Lưu — upload ảnh (nếu có) rồi tạo khoản chi

**Files:**
- Modify: `mobile/lib/features/expenses/presentation/create_expense_screen.dart`

**Interfaces:**
- Consumes: `ExpensesService.createExpense` (Task 1), `buildSplitPayload` (Task 2), `AppFailure` từ `core/error/app_failure.dart`, `dioProvider` từ `core/network/dio_client.dart`
- Produces: hàm `_submit()`, field `_isSubmitting`

- [ ] **Step 1: Thêm import, state và nút Lưu**

Thêm import:
```dart
import 'package:dio/dio.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/network/dio_client.dart';
import '../data/expenses_service.dart';
```

Thêm field:
```dart
  bool _isSubmitting = false;
```

Thêm vào cuối `_buildForm` (sau khối ảnh hóa đơn):
```dart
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
```

Thêm hàm `_submit`:
```dart
  Future<void> _submit(GroupDetail group) async {
    final preview = _currentPreview();
    if (preview.error != null || preview.shares == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(preview.error ?? 'Kiểm tra lại phần chia')),
      );
      return;
    }
    if (_selectedPayerMemberId == null || _amountController.text.isEmpty || _descriptionController.text.trim().isEmpty) {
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
        'description': _descriptionController.text.trim(),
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
```

- [ ] **Step 2: Kiểm tra biên dịch**

Run: `flutter analyze`
Expected: `No issues found!`

- [ ] **Step 3: Kiểm tra thủ công (golden path + 2 ca lỗi)**

Run: `flutter run -d chrome`:
- Điền đủ form, kiểu Chia đều, bấm **Lưu khoản chi** → thấy SnackBar "Đã thêm khoản chi", màn hình tự đóng.
- Vào lại nhóm đó, tab **Nhật ký**: xác nhận khoản chi mới hiện ra (do backend tự ghi `EXPENSE_CREATED`, đã xác nhận ở Task 0 — không cần code thêm).
- Thử để trống **Tên khoản chi** rồi bấm Lưu → thấy SnackBar báo thiếu, không gọi API (kiểm tra tab Network không có request `/expenses`).
- Kiểu Phần trăm, cố tình để tổng ≠ 100% rồi bấm Lưu → chặn lại bằng đúng lỗi hiện sẵn trong summary, không gọi API.

- [ ] **Step 4: Commit**

```bash
git add mobile/lib/features/expenses/presentation/create_expense_screen.dart
git commit -m "feat(expenses): wire submit flow — upload receipt then create expense"
```

---

### Task 9: Nối 3 điểm vào

**Files:**
- Modify: `mobile/lib/features/home/presentation/home_screen.dart:366`
- Modify: `mobile/lib/features/groups/presentation/group_detail_screen.dart:74-82,133-137`

**Interfaces:**
- Consumes: `AppRoute.createExpense` (Task 4)

- [ ] **Step 1: Trang chủ — nút "Thêm chi tiêu"**

Sửa `mobile/lib/features/home/presentation/home_screen.dart:366`, đổi:
```dart
                onTap: () {},
```
(dòng ngay dưới `label: 'Thêm chi tiêu'`) thành:
```dart
                onTap: () => context.push(AppRoute.createExpense),
```

- [ ] **Step 2: Chi tiết nhóm — nút "Thêm khoản chi" + FAB**

Thêm import vào đầu `mobile/lib/features/groups/presentation/group_detail_screen.dart`:
```dart
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
```

Sửa dòng 134 (`onPressed: () => _comingSoon(context)` của nút **Thêm khoản chi**) thành:
```dart
                          onPressed: () => context.push('${AppRoute.createExpense}?groupId=${group.id}'),
```

Thêm `floatingActionButton` vào `Scaffold` của `GroupDetailScreen` (dòng 74-81):
```dart
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('${AppRoute.createExpense}?groupId=$groupId'),
        child: const Icon(Icons.add_rounded),
      ),
      body: AsyncValueView(
        value: groupAsync,
        onRetry: () => ref.invalidate(_groupDetailProvider(groupId)),
        data: (group) => _GroupDetailBody(group: group),
      ),
    );
```

- [ ] **Step 2: Kiểm tra biên dịch**

Run: `flutter analyze`
Expected: `No issues found!`

- [ ] **Step 3: Kiểm tra thủ công cả 3 điểm vào**

Run: `flutter run -d chrome`:
- Trang chủ → bấm **Thêm chi tiêu** → mở đúng form có dropdown chọn nhóm.
- Vào một nhóm → bấm **Thêm khoản chi** → mở đúng form, không có dropdown chọn nhóm, tiêu đề/ngữ cảnh đúng nhóm đó.
- Vào một nhóm → bấm FAB **+** → mở đúng form giống hệt trên.
- Sau khi lưu ở cả 3 đường, quay lại màn chi tiết nhóm, xác nhận danh sách nhật ký cập nhật (do `Navigator.pop(true)` — nếu muốn tự invalidate ngay khi quay lại, thêm `.then((changed) { if (changed == true) ref.invalidate(_groupDetailProvider(groupId)); })` vào cả hai lời gọi `context.push` ở bước trên).

- [ ] **Step 4: Commit**

```bash
git add mobile/lib/features/home/presentation/home_screen.dart mobile/lib/features/groups/presentation/group_detail_screen.dart
git commit -m "feat(expenses): wire 3 entry points to CreateExpenseScreen"
```

---

## Self-Review (đã chạy)

- **Bao phủ spec:** Mục 2 (điểm vào/routing) → Task 4, 9. Mục 3 (trường form) → Task 5. Mục 4 (4 kiểu chia + xem trước + chú thích 1đ) → Task 2, 3, 6. Mục 5 (ảnh hóa đơn trễ) → Task 7, 8. Mục 6 (gọi API) → Task 1, 8. Mục 7 (ghi nhật ký) → đã có sẵn ở backend, chỉ ghi chú kiểm tra thủ công ở Task 8. Mục 8 (xử lý lỗi) → Task 8. Mục 9 (kiểm thử) → Task 2, 3.
- **Không có placeholder:** đã rà, không còn "TBD"/"tự thêm sau" nào ở phần code thật (chỉ có 2 chỗ ghi chú "task sau" ở Task 5 nói rõ đúng số task nào sẽ bổ sung, không mơ hồ).
- **Nhất quán tên/kiểu:** `SplitMethod`, `buildSplitPayload`, `toSplitInput`, `roundingNoteFor` dùng đúng tên xuyên suốt Task 2, 3, 6, 8. `CreateExpenseScreen(groupId: ...)` khớp giữa Task 4 (route) và Task 5 (constructor).
