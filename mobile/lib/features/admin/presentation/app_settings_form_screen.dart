import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../app_settings/data/app_settings_service.dart';
import '../../app_settings/domain/app_settings.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Sửa tên, logo và màu chủ đạo của ứng dụng. Pop về `true` khi lưu thành công; theme toàn app
/// đổi ngay vì [appSettingsProvider] được tải lại. Cần mạng (máy chủ là nguồn sự thật).
class AppSettingsFormScreen extends ConsumerStatefulWidget {
  const AppSettingsFormScreen({super.key});

  @override
  ConsumerState<AppSettingsFormScreen> createState() => _AppSettingsFormScreenState();
}

class _AppSettingsFormScreenState extends ConsumerState<AppSettingsFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AppSettings _original = ref.read(currentAppSettingsProvider);
  late final _name = TextEditingController(text: _original.appName);
  late String? _logoUrl = _original.logoUrl;
  late String _color = _original.primaryColor;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _showError(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBarNow(
      SnackBar(content: Text(userMessage(e)), backgroundColor: Theme.of(context).colorScheme.error),
    );
  }

  Future<void> _pickLogo() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, imageQuality: 85);
    if (file == null) return;
    setState(() => _busy = true);
    try {
      final url = await ref.read(appSettingsServiceProvider).uploadLogo(file);
      if (mounted) setState(() => _logoUrl = url);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final name = _name.text.trim();
    final body = <String, dynamic>{
      if (name != _original.appName) 'appName': name,
      if (_logoUrl != _original.logoUrl) 'logoUrl': _logoUrl,
      if (_color != _original.primaryColor) 'primaryColor': _color,
    };
    if (body.isEmpty) {
      Navigator.of(context).pop(false);
      return;
    }

    setState(() => _busy = true);
    try {
      await ref.read(appSettingsServiceProvider).update(body);
      ref.invalidate(appSettingsProvider);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;
    final scheme = Theme.of(context).colorScheme;
    final logoUrl = _logoUrl;

    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt ứng dụng')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (offline)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('Đang offline — cần có mạng để lưu cài đặt.', style: TextStyle(color: scheme.error)),
              ),
            TextFormField(
              controller: _name,
              maxLength: 50,
              decoration: const InputDecoration(labelText: 'Tên ứng dụng'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Bắt buộc' : null,
            ),
            const SizedBox(height: 16),
            const Text('Logo', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    width: 64,
                    height: 64,
                    color: scheme.primaryContainer,
                    child: logoUrl == null
                        ? Icon(Icons.groups_rounded, color: scheme.onPrimaryContainer)
                        : Image.network(
                            logoUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                Icon(Icons.broken_image_outlined, color: scheme.onPrimaryContainer),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: offline || _busy ? null : _pickLogo,
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Chọn ảnh'),
                ),
                if (logoUrl != null)
                  TextButton(
                    onPressed: _busy ? null : () => setState(() => _logoUrl = null),
                    child: const Text('Gỡ logo'),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            const Text('Màu chủ đạo', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final option in appPrimaryColors)
                  Semantics(
                    button: true,
                    selected: option.hex == _color,
                    label: option.label,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _color = option.hex),
                      child: CircleAvatar(
                        radius: 22,
                        backgroundColor: colorFromHex(option.hex),
                        child: option.hex == _color
                            ? Icon(Icons.check, color: AppTheme.isPastel(colorFromHex(option.hex)) ? Colors.black87 : Colors.white)
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              appPrimaryColors.firstWhere((c) => c.hex == _color).label,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: offline || _busy ? null : _save,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }
}
