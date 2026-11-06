import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../data/bank_listener_bridge.dart';
import '../domain/bank_listener_setup.dart';

/// Spec Mục 3.4. Màn công bố đi TRƯỚC màn xin quyền: Android sẽ hiện câu "đọc tất cả thông báo",
/// người dùng chưa được giải thích thì từ chối. Nội dung dưới đây là lời hứa mã nguồn phải giữ —
/// khớp đúng `NotificationFilter.kt` và quy tắc lưu trữ ở Mục 2.4.
///
/// Notification access không có hộp thoại hay callback: ném người dùng sang cài đặt, họ tự gạt, tự
/// quay lại, ứng dụng KHÔNG được báo. Nên mỗi lần quay lại đều kiểm quyền thật trước khi đăng ký.
class BankListenerDisclosureScreen extends ConsumerStatefulWidget {
  const BankListenerDisclosureScreen({super.key});

  @override
  ConsumerState<BankListenerDisclosureScreen> createState() =>
      _BankListenerDisclosureScreenState();
}

class _BankListenerDisclosureScreenState
    extends ConsumerState<BankListenerDisclosureScreen>
    with WidgetsBindingObserver {
  bool _sentToSettings = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _sentToSettings) _finish();
  }

  Future<void> _agree() async {
    final bridge = ref.read(bankListenerBridgeProvider);
    // Đã có quyền sẵn (cài lại app, hoặc bật bằng adb lúc phát triển) thì không cần ra cài đặt.
    if ((await bridge.status()).permissionGranted) return _finish();
    setState(() {
      _sentToSettings = true;
      _error = null;
    });
    await bridge.openPermissionSettings();
  }

  Future<void> _finish() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final status = await ref.read(bankListenerBridgeProvider).status();
      if (!status.permissionGranted) {
        if (mounted) {
          setState(() => _error =
              'Chưa bật quyền. Trong cài đặt, tìm "Tự động ghi nhận thanh toán" '
                  '(hoặc tên ứng dụng), gạt công tắc, rồi quay lại đây.');
        }
        return;
      }
      final profile = await ref.read(userProfileNotifierProvider.future);
      await ref.read(bankListenerSetupProvider).enable(profile.id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = 'Không đăng ký được thiết bị: ${userMessage(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const promises = [
      'Chỉ đọc thông báo của những ứng dụng ngân hàng trong danh sách, không phải mọi ứng dụng.',
      'Chỉ thông báo chứa mã giao dịch của nhóm (mã in trên QR thanh toán) mới được gửi đi. Mọi thông báo khác bị bỏ '
          'ngay trên máy — không lưu, không gửi.',
      'Nội dung thông báo gửi đi bị xoá khỏi máy chủ sau 48 giờ khi đã xử lý xong (giữ tối đa 30 ngày '
          'nếu cần quản trị viên kiểm tra).',
      'Tắt bất cứ lúc nào, và thu hồi được từng thiết bị.',
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Tự động ghi nhận thanh toán')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: scheme.primaryContainer, shape: BoxShape.circle),
              child: Icon(Icons.notifications_active_rounded,
                  size: 36, color: scheme.onPrimaryContainer),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Khi bạn nhận hoặc chuyển tiền cho thành viên trong nhóm, ứng dụng đọc thông báo của ứng dụng '
            'ngân hàng để tự đánh dấu thanh toán — không phải bấm xác nhận.',
            style: TextStyle(fontSize: 16),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  for (final p in promises)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.check_circle_rounded,
                              size: 18, color: scheme.primary),
                          const SizedBox(width: 8),
                          Expanded(child: Text(p)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Ở bước sau, Android sẽ cảnh báo ứng dụng "đọc được tất cả thông báo". Đó là câu chung của hệ '
            'thống cho quyền này; ứng dụng chỉ làm đúng những điều ở trên.',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: TextStyle(color: scheme.error)),
          ],
          const SizedBox(height: 24),
          if (_sentToSettings) ...[
            Text('Gạt công tắc trong cài đặt xong thì quay lại đây.',
                style: TextStyle(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            OutlinedButton(
                onPressed: _busy ? null : _finish,
                child: const Text('Tôi đã bật xong')),
            const SizedBox(height: 8),
          ],
          FilledButton(
            onPressed: _busy ? null : _agree,
            child: Text(
                _sentToSettings ? 'Mở lại cài đặt' : 'Đồng ý và mở cài đặt'),
          ),
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Để sau')),
        ],
      ),
    );
  }
}
