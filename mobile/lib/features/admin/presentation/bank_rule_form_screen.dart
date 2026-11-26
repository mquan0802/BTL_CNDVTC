import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/widgets/offline_data_note.dart';
import '../../bank_listener/data/bank_listener_bridge.dart';
import '../data/bank_rules_admin_service.dart';
import '../domain/amount_pattern.dart';
import '../domain/failure_diagnosis.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Thêm/sửa một dòng `bank_rules` (spec Mục 5). Không có nút Xoá — chỉ tắt `enabled` ở danh sách.
/// Nút "Thử ngay" là thứ làm màn này dùng được: thấy ngay regex bắt ra 2000 hay bắt nhầm số dư.
class BankRuleFormScreen extends ConsumerStatefulWidget {
  const BankRuleFormScreen({this.rule, this.prefill, super.key});

  final BankRule? rule;

  /// Mở từ màn "Chưa đọc được": điền thông báo thật vào ô mẫu của chiều đó và sinh lại regex từ nó.
  final ({SampleKind kind, String text})? prefill;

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
  late String? _bankCode = widget.rule?.bankCode;
  bool _busy = false;
  String? _dryRunText;
  List<String> _errors = const [];
  String? _creditHint;
  String? _debitHint;

  @override
  void initState() {
    super.initState();
    final prefill = widget.prefill;
    if (prefill == null) return;
    final credit = prefill.kind == SampleKind.credit;
    (credit ? _sample : _debitSample).text = prefill.text;
    // Mẫu cũ đã không đọc được thông báo này, nên ghi đè regex bằng regex đoán từ chính nó.
    _applySuggestion(credit: credit, overwrite: true);
  }

  @override
  void dispose() {
    for (final c in [_code, _label, _package, _credit, _sample, _debit, _debitSample]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _optional(TextEditingController c) => c.text.trim().isEmpty ? null : c.text;

  /// Đoán regex từ văn bản mẫu. Tự động (lúc gõ/dán) thì không ghi đè regex admin đã có; nút bấm thì ghi đè.
  void _suggest({required bool credit, bool overwrite = false}) =>
      setState(() => _applySuggestion(credit: credit, overwrite: overwrite));

  void _applySuggestion({required bool credit, required bool overwrite}) {
    final sample = credit ? _sample : _debitSample;
    final target = credit ? _credit : _debit;
    if (sample.text.trim().isEmpty || (!overwrite && target.text.trim().isNotEmpty)) return;
    final pattern = suggestAmountPattern(sample.text, credit: credit);
    final hint = pattern != null
        ? null
        : 'Không tự đoán được số tiền ${credit ? 'vào (cần dạng +2,000VND)' : 'ra (cần dạng -2,000VND)'} — '
            'hãy nhập regex tay.';
    if (pattern != null) target.text = pattern;
    if (credit) {
      _creditHint = hint;
    } else {
      _debitHint = hint;
    }
  }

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

  Future<void> _save() async {
    if (_bankCode == null) {
      // Thiếu ngân hàng thì ngân hàng này không bao giờ hiện ở bộ chọn tài khoản nhận tiền.
      setState(() => _errors = const ['Chọn ngân hàng cho quy tắc này']);
      return;
    }
    await _call(() async {
      final service = ref.read(bankRulesAdminServiceProvider);
      final body = {
        ..._patterns(),
        'label': _label.text.trim(),
        'bankCode': _bankCode,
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
  }

  /// Spec Mục 3.6: mẫu hứng được trên máy admin → dán thẳng vào ô văn bản mẫu.
  Future<void> _pasteSample() async {
    final samples = await ref.read(bankListenerBridgeProvider).readSamples();
    if (!mounted) return;
    if (samples.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBarNow(
        const SnackBar(
          content: Text('Chưa có mẫu nào. Bật "Hứng mẫu" ở màn Tự động ghi nhận thanh toán rồi tự chuyển '
              '2.000đ cho chính mình với nội dung chứa mã giao dịch của một thanh toán trong app.'),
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
    _suggest(credit: true);
  }

  /// Văn bản mẫu đứng trước regex: admin dán mẫu là xong, regex tự điền và chỉ cần sửa khi đoán sai.
  List<Widget> _samplePair({
    required bool credit,
    required TextEditingController sample,
    required TextEditingController pattern,
    required String sampleLabel,
    required String sampleHelper,
    required String patternLabel,
    required String? hint,
    Widget? pasteButton,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return [
      TextField(
        controller: sample,
        minLines: 2,
        maxLines: 5,
        onChanged: (_) => _suggest(credit: credit),
        decoration: InputDecoration(labelText: sampleLabel, helperText: sampleHelper),
      ),
      Wrap(
        spacing: 8,
        children: [
          if (pasteButton != null) pasteButton,
          TextButton.icon(
            onPressed: _busy ? null : () => _suggest(credit: credit, overwrite: true),
            icon: const Icon(Icons.auto_fix_high_rounded),
            label: const Text('Tạo regex từ văn bản mẫu'),
          ),
        ],
      ),
      if (hint != null) Text(hint, style: TextStyle(color: scheme.error)),
      const SizedBox(height: 8),
      TextField(
        controller: pattern,
        decoration: InputDecoration(
          labelText: patternLabel,
          helperText: 'Tự tạo từ văn bản mẫu — chỉ sửa khi đoán sai',
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rule = widget.rule;
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;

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
          ref.watch(_vietQrBanksProvider).when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text('Không tải được danh sách ngân hàng: ${userMessage(e)}',
                    style: TextStyle(color: scheme.error)),
                data: (banks) => DropdownButtonFormField<String>(
                  initialValue: banks.any((b) => b.code == _bankCode) ? _bankCode : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Ngân hàng',
                    helperText: 'Người dùng chỉ chọn được ngân hàng có quy tắc đang bật làm tài khoản nhận tiền',
                  ),
                  items: [
                    for (final bank in banks)
                      DropdownMenuItem(value: bank.code, child: Text('${bank.name} (${bank.code})')),
                  ],
                  onChanged: (v) => setState(() => _bankCode = v),
                ),
              ),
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
          ..._samplePair(
            credit: true,
            sample: _sample,
            pattern: _credit,
            sampleLabel: 'Văn bản mẫu tiền vào',
            sampleHelper: 'Nguyên văn một thông báo tiền vào thật, có mã giao dịch của nhóm',
            patternLabel: 'Mẫu tiền vào (regex)',
            hint: _creditHint,
            pasteButton: ref.read(bankListenerBridgeProvider).isSupported
                ? TextButton.icon(
                    onPressed: _busy ? null : _pasteSample,
                    icon: const Icon(Icons.content_paste_rounded),
                    label: const Text('Dán từ mẫu đã hứng'),
                  )
                : null,
          ),
          const SizedBox(height: 20),
          ..._samplePair(
            credit: false,
            sample: _debitSample,
            pattern: _debit,
            sampleLabel: 'Văn bản mẫu tiền ra',
            sampleHelper: 'Không bắt buộc — nguyên văn một thông báo tiền ra thật',
            patternLabel: 'Mẫu tiền ra (regex, không bắt buộc)',
            hint: _debitHint,
          ),
          const SizedBox(height: 16),
          if (_dryRunText != null)
            Text(_dryRunText!, style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600)),
          for (final e in _errors) Text('• $e', style: TextStyle(color: scheme.error)),
          const SizedBox(height: 16),
          if (offline) const OfflineDataNote(savedAt: null, actionsNeedingNetwork: 'Thử ngay, Lưu'),
          Row(
            children: [
              Expanded(child: OutlinedButton(onPressed: _busy || offline ? null : _dryRun, child: const Text('Thử ngay'))),
              const SizedBox(width: 12),
              Expanded(child: FilledButton(onPressed: _busy || offline ? null : _save, child: const Text('Lưu'))),
            ],
          ),
        ],
      ),
    );
  }
}

/// Đủ danh sách VietQR cho ô "Ngân hàng" — chỉ admin dùng, đóng màn là bỏ.
final _vietQrBanksProvider =
    FutureProvider.autoDispose((ref) => ref.watch(bankRulesAdminServiceProvider).vietQrBanks());
