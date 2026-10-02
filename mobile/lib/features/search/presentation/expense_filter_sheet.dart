import 'package:flutter/material.dart';

import '../../groups/data/groups_service.dart';
import '../data/expense_search_service.dart';

/// Bảng chọn điều kiện lọc (ngày, người trả, thành viên phải chịu, trạng
/// thái) — không có mục danh mục, xem ghi chú ở `ExpenseSearchFilter`.
Future<ExpenseSearchFilter?> showExpenseFilterSheet(
  BuildContext context, {
  required ExpenseSearchFilter initial,
  required List<GroupMember> members,
}) {
  return showModalBottomSheet<ExpenseSearchFilter>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ExpenseFilterSheet(initial: initial, members: members),
  );
}

class _ExpenseFilterSheet extends StatefulWidget {
  const _ExpenseFilterSheet({required this.initial, required this.members});

  final ExpenseSearchFilter initial;
  final List<GroupMember> members;

  @override
  State<_ExpenseFilterSheet> createState() => _ExpenseFilterSheetState();
}

class _ExpenseFilterSheetState extends State<_ExpenseFilterSheet> {
  late Set<String> _statuses;
  late Set<String> _paidByMemberIds;
  late Set<String> _sharedByMemberIds;
  DateTime? _from;
  DateTime? _to;

  @override
  void initState() {
    super.initState();
    _statuses = {...widget.initial.statuses ?? const {}};
    _paidByMemberIds = {...widget.initial.paidByMemberIds};
    _sharedByMemberIds = {...widget.initial.sharedByMemberIds};
    _from = widget.initial.from;
    _to = widget.initial.to;
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: (isFrom ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _from = picked;
      } else {
        _to = picked;
      }
    });
  }

  void _apply() {
    // Chọn cả hai trạng thái == không lọc gì (giống server mặc định).
    final normalizedStatuses = _statuses.length == 2 ? null : (_statuses.isEmpty ? null : _statuses);

    Navigator.of(context).pop(
      ExpenseSearchFilter(
        from: _from,
        to: _to,
        paidByMemberIds: _paidByMemberIds.toList(),
        sharedByMemberIds: _sharedByMemberIds.toList(),
        statuses: normalizedStatuses,
        q: widget.initial.q,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: DraggableScrollableSheet(
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        minChildSize: 0.4,
        expand: false,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            Text('Bộ lọc', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Text('Khoảng thời gian', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pickDate(isFrom: true),
                    child: Text(_from == null ? 'Từ ngày' : '${_from!.day}/${_from!.month}/${_from!.year}'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pickDate(isFrom: false),
                    child: Text(_to == null ? 'Đến ngày' : '${_to!.day}/${_to!.month}/${_to!.year}'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Trạng thái', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('Đang mở'),
                  selected: _statuses.contains('ACTIVE'),
                  onSelected: (v) => setState(() => v ? _statuses.add('ACTIVE') : _statuses.remove('ACTIVE')),
                ),
                FilterChip(
                  label: const Text('Đã khóa'),
                  selected: _statuses.contains('LOCKED'),
                  onSelected: (v) => setState(() => v ? _statuses.add('LOCKED') : _statuses.remove('LOCKED')),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Người đã trả', style: Theme.of(context).textTheme.labelLarge),
            for (final member in widget.members)
              CheckboxListTile(
                title: Text(member.displayName),
                value: _paidByMemberIds.contains(member.id),
                onChanged: (v) => setState(
                  () => (v ?? false) ? _paidByMemberIds.add(member.id) : _paidByMemberIds.remove(member.id),
                ),
              ),
            const SizedBox(height: 12),
            Text('Thành viên phải chịu', style: Theme.of(context).textTheme.labelLarge),
            for (final member in widget.members)
              CheckboxListTile(
                title: Text(member.displayName),
                value: _sharedByMemberIds.contains(member.id),
                onChanged: (v) => setState(
                  () => (v ?? false) ? _sharedByMemberIds.add(member.id) : _sharedByMemberIds.remove(member.id),
                ),
              ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _apply, child: const Text('Áp dụng')),
          ],
        ),
      ),
    );
  }
}
