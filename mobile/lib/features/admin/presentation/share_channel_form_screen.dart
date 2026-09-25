import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../share_channels/data/share_channels_service.dart';

const _launchTypeLabels = {
  'url_template': 'Mở URL (thay {link})',
  'copy_then_open': 'Sao chép rồi mở app',
  'system_share': 'Share sheet hệ điều hành',
};

/// Tạo kênh mới (`channel == null`) hoặc sửa kênh có sẵn. Pop về `true` khi lưu
/// thành công. Máy chủ là nơi kiểm tra dữ liệu cuối cùng (Mục 7.10).
class ShareChannelFormScreen extends ConsumerStatefulWidget {
  const ShareChannelFormScreen({super.key, this.channel});

  final ShareChannel? channel;

  @override
  ConsumerState<ShareChannelFormScreen> createState() => _ShareChannelFormScreenState();
}

class _ShareChannelFormScreenState extends ConsumerState<ShareChannelFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _key = TextEditingController(text: widget.channel?.key);
  late final _label = TextEditingController(text: widget.channel?.label);
  late final _iconUrl = TextEditingController(text: widget.channel?.iconUrl);
  late final _urlTemplate = TextEditingController(text: widget.channel?.urlTemplate);
  late final _sortOrder = TextEditingController(text: '${widget.channel?.sortOrder ?? 0}');
  late String _launchType = widget.channel?.launchType ?? 'url_template';
  bool _saving = false;

  bool get _isEdit => widget.channel != null;

  @override
  void dispose() {
    for (final c in [_key, _label, _iconUrl, _urlTemplate, _sortOrder]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final iconUrl = _iconUrl.text.trim();
    final body = <String, dynamic>{
      if (!_isEdit) 'key': _key.text.trim(),
      'label': _label.text.trim(),
      'iconUrl': iconUrl.isEmpty ? null : iconUrl,
      'launchType': _launchType,
      'urlTemplate': _launchType == 'system_share' ? null : _urlTemplate.text.trim(),
      'sortOrder': int.tryParse(_sortOrder.text.trim()) ?? 0,
    };

    try {
      final service = ref.read(shareChannelsServiceProvider);
      if (_isEdit) {
        await service.adminUpdate(widget.channel!.id, body);
      } else {
        await service.adminCreate(body);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      final message = e is DioException && e.error is ApiException
          ? (e.error as ApiException).message
          : e.toString();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Theme.of(context).colorScheme.error),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? value) => (value == null || value.trim().isEmpty) ? 'Bắt buộc' : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Sửa kênh chia sẻ' : 'Thêm kênh chia sẻ')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _key,
              enabled: !_isEdit,
              decoration: const InputDecoration(
                labelText: 'Mã kênh (key)',
                helperText: 'Chữ thường, số, gạch dưới — không đổi được sau khi tạo',
              ),
              validator: (v) =>
                  RegExp(r'^[a-z0-9_]{2,30}$').hasMatch(v?.trim() ?? '') ? null : 'Chỉ gồm a-z, 0-9, _ (2–30 ký tự)',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _label,
              decoration: const InputDecoration(labelText: 'Tên hiển thị'),
              validator: _required,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _launchType,
              decoration: const InputDecoration(labelText: 'Kiểu mở kênh'),
              items: [
                for (final type in ShareChannel.launchTypes)
                  DropdownMenuItem(value: type, child: Text(_launchTypeLabels[type]!)),
              ],
              onChanged: (value) => setState(() => _launchType = value ?? _launchType),
            ),
            if (_launchType != 'system_share') ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _urlTemplate,
                decoration: InputDecoration(
                  labelText: 'Mẫu URL',
                  helperText: _launchType == 'url_template'
                      ? 'Bắt buộc chứa {link}, VD: https://t.me/share/url?url={link}'
                      : 'URL mở app, VD: zalo://',
                ),
                validator: (v) {
                  final value = v?.trim() ?? '';
                  if (value.isEmpty) return 'Bắt buộc';
                  if (_launchType == 'url_template' && !value.contains('{link}')) return 'Phải chứa {link}';
                  return null;
                },
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _iconUrl,
              decoration: const InputDecoration(labelText: 'URL icon (https, tùy chọn)'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _sortOrder,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Thứ tự hiển thị'),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Đang lưu...' : 'Lưu'),
            ),
          ],
        ),
      ),
    );
  }
}
