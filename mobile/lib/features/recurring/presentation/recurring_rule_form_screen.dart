import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../expenses/domain/split_method.dart';
import '../../groups/data/groups_service.dart';
import '../data/recurring_service.dart';
import '../domain/recurring_models.dart';
import '../../../core/widgets/snack_bar_now.dart';

const _splitLabels = {
  SplitMethod.equal: 'Chia đều',
  SplitMethod.exact: 'Số tiền',
  SplitMethod.percentage: 'Phần trăm',
};

/// Form tạo / sửa lịch (spec B7). `rule == null` = tạo mới; loại lịch chỉ chọn được lúc tạo.
class RecurringRuleFormScreen extends ConsumerStatefulWidget {
  const RecurringRuleFormScreen({required this.group, this.rule, super.key});

  final GroupDetail group;
  final RecurringRule? rule;

  @override
  ConsumerState<RecurringRuleFormScreen> createState() => _RecurringRuleFormScreenState();
}

class _RecurringRuleFormScreenState extends ConsumerState<RecurringRuleFormScreen> {
  late final bool _isCreate = widget.rule == null;
  late String _kind = widget.rule?.kind ?? kindExpense;
  late final _title = TextEditingController(text: widget.rule?.title ?? '');
  late String _cadence = widget.rule?.cadence ?? 'MONTHLY';
  late DateTime _day;
  late int _hour;
  late int _minute;
  bool _scheduleChanged = false;
  DateTime? _endsOn;

  late bool _requiresConfirmation = widget.rule?.requiresConfirmation ?? false;
  late final _amount = TextEditingController(text: widget.rule?.amount ?? '');
  String? _payer;
  SplitMethod _splitMethod = SplitMethod.equal;
  final Set<String> _equal = {};
  final Map<String, TextEditingController> _values = {};
  bool _saving = false;

  List<GroupMember> get _members => widget.group.members;

  @override
  void initState() {
    super.initState();
    final rule = widget.rule;
    // Giờ chạy hiểu theo giờ VN, không theo múi giờ máy — cùng quy ước với vietnamIso.
    final vn = (rule?.nextRunAt ?? DateTime.now().toUtc().add(const Duration(days: 1))).toUtc().add(
          const Duration(hours: 7),
        );
    _day = DateTime(vn.year, vn.month, vn.day);
    _hour = rule == null ? 8 : vn.hour;
    _minute = rule == null ? 0 : vn.minute;
    if (rule?.endsOn != null) _endsOn = DateTime.parse(rule!.endsOn!);

    for (final m in _members) {
      _values[m.id] = TextEditingController();
    }
    _payer = rule?.paidByMemberId ?? _members.where((m) => m.role == 'OWNER').firstOrNull?.id ?? _members.first.id;
    _loadSplit(rule?.defaultSplit);
  }

  void _loadSplit(Map<String, dynamic>? split) {
    if (split == null) {
      _equal.addAll(_members.map((m) => m.id));
      return;
    }
    switch (split['kind']) {
      case 'EXACT':
        _splitMethod = SplitMethod.exact;
        _fill(split['amounts']);
      case 'PERCENTAGE':
        _splitMethod = SplitMethod.percentage;
        _fill(split['percents']);
      case 'SHARE': // kiểu cũ đã bỏ khỏi giao diện: mở lại dạng số tiền, tổng thiếu thì form báo để sửa
        _splitMethod = SplitMethod.exact;
        _fill(split['shares']);
      default:
        _equal.addAll((split['participants'] as List<dynamic>? ?? const []).cast<String>());
    }
  }

  void _fill(Object? values) {
    for (final entry in (values as Map<String, dynamic>? ?? const {}).entries) {
      _values[entry.key]?.text = '${entry.value}';
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    for (final c in _values.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> _filled() => {
        for (final e in _values.entries)
          if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
      };

  Map<String, dynamic> _split() {
    final filled = _filled();
    return buildSplitPayload(
      method: _splitMethod,
      participants: _equal.toList(),
      amounts: filled,
      percents: filled.map((k, v) => MapEntry(k, double.tryParse(v.replaceAll(',', '.')) ?? 0)),
    );
  }

  String? _validate() {
    if (_title.text.trim().isEmpty) return 'Nhập tên lịch';
    if (_kind == kindDebtReminder) return null;
    if (_payer == null) return 'Chọn người phụ trách';
    if (!_requiresConfirmation && _amount.text.trim().isEmpty) return 'Khoản tự động cần có số tiền';
    if (_splitMethod == SplitMethod.equal ? _equal.isEmpty : _filled().isEmpty) {
      return 'Chọn ít nhất một người để chia';
    }
    return null;
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(problem)));
      return;
    }
    final payload = buildRulePayload(
      isCreate: _isCreate,
      kind: _kind,
      title: _title.text,
      cadence: _cadence,
      nextRunAt: _isCreate || _scheduleChanged ? vietnamIso(_day, _hour, _minute) : null,
      endsOn: _endsOn == null ? null : dateKey(_endsOn!),
      requiresConfirmation: _requiresConfirmation,
      amount: _amount.text.trim(),
      paidByMemberId: _payer,
      split: _split(),
    );
    setState(() => _saving = true);
    try {
      final service = ref.read(recurringServiceProvider);
      if (_isCreate) {
        await service.createRule(widget.group.id, payload);
      } else {
        await service.updateRule(widget.rule!.id, payload);
      }
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(userMessage(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
    );
    if (picked != null) {
      setState(() {
        _day = picked;
        _scheduleChanged = true;
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay(hour: _hour, minute: _minute));
    if (picked != null) {
      setState(() {
        _hour = picked.hour;
        _minute = picked.minute;
        _scheduleChanged = true;
      });
    }
  }

  Future<void> _pickEndsOn() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endsOn ?? _day,
      firstDate: _day,
      lastDate: DateTime.now().add(const Duration(days: 365 * 10)),
    );
    if (picked != null) setState(() => _endsOn = picked);
  }

  void _setKind(String kind) {
    setState(() {
      _kind = kind;
      if (!cadencesFor(kind).contains(_cadence)) _cadence = 'MONTHLY';
    });
  }

  void _setRequiresConfirmation(bool value) {
    setState(() {
      _requiresConfirmation = value;
      if (!splitMethodsFor(requiresConfirmation: value).contains(_splitMethod)) {
        _splitMethod = SplitMethod.equal;
        if (_equal.isEmpty) _equal.addAll(_members.map((m) => m.id));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isExpense = _kind == kindExpense;
    final digits = [FilteringTextInputFormatter.digitsOnly];

    return Scaffold(
      appBar: AppBar(title: Text(_isCreate ? 'Thêm lịch định kỳ' : 'Sửa lịch')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (_isCreate) ...[
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: kindExpense, label: Text('Khoản chi'), icon: Icon(Icons.receipt_long_rounded)),
                ButtonSegment(value: kindDebtReminder, label: Text('Nhắc nợ'), icon: Icon(Icons.alarm_rounded)),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => _setKind(s.first),
            ),
            const SizedBox(height: 12),
          ],
          if (!isExpense)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Đến giờ, hệ thống nhắc những ai đang nợ trong nhóm. Mỗi người tối đa 1 lần mỗi ngày.'),
            ),
          TextField(
            controller: _title,
            decoration: InputDecoration(
              labelText: 'Tên lịch',
              hintText: isExpense ? 'Ví dụ: Tiền nhà' : 'Ví dụ: Nhắc nợ mùng 5',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('cadence-$_kind'),
            initialValue: _cadence,
            decoration: const InputDecoration(labelText: 'Chu kỳ'),
            items: [
              for (final c in cadencesFor(_kind)) DropdownMenuItem(value: c, child: Text(cadenceLabel(c))),
            ],
            onChanged: (v) => setState(() => _cadence = v ?? _cadence),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_rounded),
            title: Text(_isCreate ? 'Chạy lần đầu' : 'Lần chạy kế tiếp'),
            subtitle: Text(formatDateForDisplay(_day)),
            onTap: _pickDay,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule_rounded),
            title: const Text('Giờ chạy'),
            subtitle: Text('${_hour.toString().padLeft(2, '0')}:${_minute.toString().padLeft(2, '0')}'),
            onTap: _pickTime,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_busy_rounded),
            title: const Text('Kết thúc vào'),
            subtitle: Text(_endsOn == null ? 'Không kết thúc' : formatDateForDisplay(_endsOn!)),
            trailing: _endsOn == null
                ? null
                : IconButton(
                    tooltip: 'Bỏ ngày kết thúc',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setState(() => _endsOn = null),
                  ),
            onTap: _pickEndsOn,
          ),
          if (isExpense) ...[
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Nhập số tiền mỗi kỳ'),
              subtitle: const Text('Tắt = tự tạo khoản chi với số tiền cố định.'),
              value: _requiresConfirmation,
              onChanged: _setRequiresConfirmation,
            ),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: digits,
              decoration: InputDecoration(
                labelText: _requiresConfirmation ? 'Số tiền gợi ý (không bắt buộc)' : 'Số tiền',
                suffixText: 'đ',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _payer,
              decoration: const InputDecoration(labelText: 'Người phụ trách (người trả)'),
              items: [for (final m in _members) DropdownMenuItem(value: m.id, child: Text(m.displayName))],
              onChanged: (v) => setState(() => _payer = v),
            ),
            const SizedBox(height: 16),
            const Text('Cách chia', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final method in splitMethodsFor(requiresConfirmation: _requiresConfirmation))
                  ChoiceChip(
                    label: Text(_splitLabels[method]!),
                    selected: _splitMethod == method,
                    onSelected: (_) => setState(() => _splitMethod = method),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (final m in _members)
              _splitMethod == SplitMethod.equal
                  ? CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(m.displayName),
                      value: _equal.contains(m.id),
                      onChanged: (v) => setState(() => v == true ? _equal.add(m.id) : _equal.remove(m.id)),
                    )
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: _values[m.id],
                        keyboardType: TextInputType.number,
                        inputFormatters: _splitMethod == SplitMethod.percentage ? null : digits,
                        decoration: InputDecoration(
                          labelText: m.displayName,
                          suffixText: switch (_splitMethod) {
                            SplitMethod.percentage => '%',
                            _ => 'đ',
                          },
                        ),
                      ),
                    ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_isCreate ? 'Tạo lịch' : 'Lưu thay đổi'),
          ),
        ],
      ),
    );
  }
}
