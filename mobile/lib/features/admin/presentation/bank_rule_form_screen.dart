import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/formatters.dart';
import '../../bank_listener/data/bank_listener_bridge.dart';
import '../data/bank_rules_admin_service.dart';

/// Thêm/sửa một dòng `bank_rules` (spec Mục 5). Không có nút Xoá — chỉ tắt `enabled` ở danh sách.
/// Nút "Thử ngay" là thứ làm màn này dùng được: thấy ngay regex bắt ra 2000 hay bắt nhầm số dư.
class BankRuleFormScreen extends ConsumerStatefulWidget {
  const BankRuleFormScreen({this.rule, super.key});

  final BankRule? rule;

  @override
  ConsumerState<BankRuleFormScreen> createState() => _BankRuleFormScreenState();
}

class _BankRuleFormScreenState extends ConsumerState<BankRuleFormScreen> {
  late final _code = TextEditingController(text: widget.rule?.code);
  late final _label = TextEditingController(text: widget.rule?.label);
  late final _package = TextEditingController(text: widget.rule?.packageName);
  late final _credit = TextEditingController(text: widget.rule?.creditAmountPattern);
  late final _sample = TextEditingController(text: widget.rule?.sampleText);
  late final _debit = TextEditingController(text: widget.rule?.debitAmountPattern);
  late final _debitSample = TextEditingController(text: widget.rule?.debitSampleText);
  late String _channel = widget.rule?.channel ?? 'PUSH';
  bool _busy = false;
  String? _dryRunText;
  List<String> _errors = const [];

  @override
  void dispose() {
    for (final c in [_code, _label, _package, _credit, _sample, _debit, _debitSample]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _optional(TextEditingController c) => c.text.trim().isEmpty ? null : c.text;

  Map<String, dynamic> _patterns() => {
        'creditAmountPattern': _credit.text,
        'debitAmountPattern': _optional(_debit),
        'sampleText': _sample.text,
        'debitSampleText': _optional(_debitSample),
      };

  Future<void> _call(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _dryRunText = null;
      _errors = const [];
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _errors = bankRuleErrors(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _dryRun() => _call(() async {
        final r = await ref.read(bankRulesAdminServiceProvider).dryRun(_patterns());
        if (!mounted) return;
        setState(() {
          _dryRunText = 'Mã ${r.refCode} · tiền vào ${formatVndForDisplay(r.creditAmount)}'
              '${r.debitAmount == null ? '' : ' · tiền ra ${formatVndForDisplay(r.debitAmount!)}'}';
        });
      });

  Future<void> _save() => _call(() async {
        final service = ref.read(bankRulesAdminServiceProvider);
        final body = {
          ..._patterns(),
          'label': _label.text.trim(),
          'channel': _channel,
          'packageName': _package.text.trim(),
        };
        final rule = widget.rule;
        if (rule == null) {
          await service.create({...body, 'code': _code.text.trim()});
        } else {
          await service.update(rule.id, body);
        }
        if (mounted) Navigator.of(context).pop(true);
      });

  /// Spec Mục 3.6: mẫu hứng được trên máy admin → dán thẳng vào ô văn bản mẫu.
  Future<void> _pasteSample() async {
    final samples = await ref.read(bankListenerBridgeProvider).readSamples();
    if (!mounted) return;
    if (samples.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chưa có mẫu nào. Bật "Hứng mẫu" ở màn Tự động ghi nhận thanh toán rồi tự chuyển '
              '2.000đ cho chính mình với nội dung chứa một mã BTL….'),
        ),
      );
      return;
    }
    final picked = await showModalBottomSheet<CapturedSample>(
      context: context,
      builder: (sheetContext) => ListView(
        shrinkWrap: true,
        children: [
          for (final s in samples.reversed)
            ListTile(title: Text(s.text), subtitle: Text(s.pkg), onTap: () => Navigator.pop(sheetContext, s)),
        ],
      ),
    );
    if (picked == null) return;
    setState(() {
      _sample.text = picked.text;
      if (_package.text.trim().isEmpty) _package.text = picked.pkg;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rule = widget.rule;

    return Scaffold(
      appBar: AppBar(title: Text(rule == null ? 'Thêm ngân hàng' : 'Sửa ${rule.label}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _code,
            enabled: rule == null,
            decoration: const InputDecoration(labelText: 'Mã', helperText: 'VD: MB_PUSH — không sửa được sau khi tạo'),
          ),
          const SizedBox(height: 12),
          TextField(controller: _label, decoration: const InputDecoration(labelText: 'Tên hiển thị')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _channel,
            decoration: const InputDecoration(labelText: 'Kênh'),
            items: const [
              DropdownMenuItem(value: 'PUSH', child: Text('PUSH — ứng dụng ngân hàng')),
              DropdownMenuItem(value: 'SMS', child: Text('SMS — tin nhắn')),
              DropdownMenuItem(value: 'EMAIL', child: Text('EMAIL')),
            ],
            onChanged: (v) => setState(() => _channel = v ?? _channel),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _package,
            decoration: const InputDecoration(labelText: 'Package name', helperText: 'VD: com.mbmobile'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _credit,
            decoration: const InputDecoration(
              labelText: 'Mẫu tiền vào (regex)',
              helperText: r'Đúng một nhóm bắt, phải đòi dấu hiệu tiền vào. VD: \+([\d.,]+)\s*VND',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _sample,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Văn bản mẫu tiền vào',
              helperText: 'Nguyên văn một thông báo thật, có mã BTL…',
            ),
          ),
          if (ref.read(bankListenerBridgeProvider).isSupported)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : _pasteSample,
                icon: const Icon(Icons.content_paste_rounded),
                label: const Text('Dán từ mẫu đã hứng'),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _debit,
            decoration: const InputDecoration(labelText: 'Mẫu tiền ra (regex, không bắt buộc)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _debitSample,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Văn bản mẫu tiền ra',
              helperText: 'Bắt buộc nếu có mẫu tiền ra',
            ),
          ),
          const SizedBox(height: 16),
          if (_dryRunText != null)
            Text(_dryRunText!, style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600)),
          for (final e in _errors) Text('• $e', style: TextStyle(color: scheme.error)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: OutlinedButton(onPressed: _busy ? null : _dryRun, child: const Text('Thử ngay'))),
              const SizedBox(width: 12),
              Expanded(child: FilledButton(onPressed: _busy ? null : _save, child: const Text('Lưu'))),
            ],
          ),
        ],
      ),
    );
  }
}
