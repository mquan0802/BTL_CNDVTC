import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/cached_fetch.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/widgets/offline_data_note.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../data/bank_listener_api.dart';
import '../data/bank_listener_bridge.dart';
import '../domain/bank_listener_setup.dart';
import 'bank_listener_disclosure_screen.dart';
import 'listener_hints.dart';
import '../../../core/widgets/snack_bar_now.dart';

// Xem được khi offline (bản lưu trên máy); thu hồi, gỡ tài khoản thì chặn tới khi có mạng.
final _devicesProvider = FutureProvider.autoDispose<Cached<List<ListenerDevice>>>((ref) {
  ref.refetchOnReconnect();
  return fetchWithCache(
    store: ref.watch(localStoreProvider),
    key: 'listener_devices',
    fetch: ref.watch(bankListenerApiProvider).listDevices,
    toJson: (devices) => [for (final d in devices) d.toJson()],
    fromJson: (json) => [for (final e in json as List<dynamic>) ListenerDevice.fromJson(e as Map<String, dynamic>)],
  );
});
final _logProvider = FutureProvider.autoDispose<List<ListenerLogEntry>>(
  (ref) => ref.watch(bankListenerBridgeProvider).readLog(),
);
final _pendingProvider = FutureProvider.autoDispose<List<PendingBankEvent>>(
  (ref) => ref.watch(bankListenerBridgeProvider).readPending(),
);
final _samplesProvider = FutureProvider.autoDispose<List<CapturedSample>>(
  (ref) => ref.watch(bankListenerBridgeProvider).readSamples(),
);

/// (mã kênh, tên, mô tả ngắn, chi tiết dài — null thì không có nút "Xem chi tiết").
/// Câu chữ SMS theo đúng spec Mục 9.4: nói thẳng cái giá riêng tư, nhưng để trong bottom sheet
/// thay vì đập thẳng vào mắt mỗi lần lướt qua danh sách kênh.
const _channels = [
  (
    'PUSH',
    'Thông báo ứng dụng ngân hàng',
    'Đáng tin nhất — đường chính.',
    null
  ),
  (
    'SMS',
    'Tin nhắn',
    'Xem thêm thông báo tin nhắn trên máy bạn.',
    'Ứng dụng sẽ xem qua thông báo tin nhắn trên máy bạn. Chỉ tin nhắn chứa mã giao dịch của nhóm mới được '
        'giữ lại và gửi đi; mọi tin khác bị bỏ ngay tại chỗ.',
  ),
  ('EMAIL', 'Email', 'Ít tin cậy — Gmail hay cắt mất mã.', null),
];

String _channelLabels(Set<String> codes) =>
    _channels.where((c) => codes.contains(c.$1)).map((c) => c.$2).join(', ');

/// Mức tổng quan cho banner ở đầu màn — gộp nhiều cờ kỹ thuật (`permissionGranted`,
/// `linkedToMe`, `needsReRegister`, `clockSkew`, `attentionCount`...) thành MỘT câu người dùng
/// đọc được ngay, thay vì bắt họ tự suy ra từ 5 dòng trạng thái rời rạc.
enum _Health { good, suggestion, warning, off }

_Health _healthOf(ListenerStatus s) {
  if (!s.permissionGranted || !s.registered) return _Health.off;
  if (s.needsReRegister || s.clockSkew || s.attentionCount > 0) {
    return _Health.warning;
  }
  if (s.active) return _Health.good;
  return _Health.suggestion;
}

String _bannerSubtitle(_Health health, ListenerStatus s) => switch (health) {
      _Health.good => 'Đang nghe qua ${_channelLabels(s.channels)}.',
      _Health.suggestion => 'Còn một bước nữa — xem bên dưới.',
      _Health.warning => 'Xem chi tiết bên dưới để khắc phục.',
      _Health.off =>
        'Bật để tự động ghi nhận khi có người chuyển/nhận tiền, không cần bấm xác nhận.',
    };

/// Hồ sơ → Tự động ghi nhận thanh toán (spec Mục 3.6). Mọi trạng thái đọc lại từ Kotlin mỗi lần mở
/// và mỗi lần ứng dụng quay lại foreground — người dùng có thể vừa tắt quyền trong cài đặt máy.
class BankListenerScreen extends ConsumerStatefulWidget {
  const BankListenerScreen({super.key});

  @override
  ConsumerState<BankListenerScreen> createState() => _BankListenerScreenState();
}

class _BankListenerScreenState extends ConsumerState<BankListenerScreen>
    with WidgetsBindingObserver {
  bool _busy = false;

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
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    ref
      ..invalidate(listenerStatusProvider)
      ..invalidate(_devicesProvider)
      ..invalidate(_logProvider)
      ..invalidate(_pendingProvider)
      ..invalidate(_samplesProvider);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } catch (e) {
      messenger
          .showSnackBarNow(SnackBar(content: Text('Không thực hiện được: ${userMessage(e)}')));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _refresh();
      }
    }
  }

  Future<void> _enable() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const BankListenerDisclosureScreen()),
    );
    if (mounted) _refresh();
  }

  Future<void> _revoke(ListenerDevice device) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Thu hồi thiết bị?'),
        content: Text(
            'Máy "${device.label}" sẽ không gửi được sự kiện ngân hàng nào nữa.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Thu hồi')),
        ],
      ),
    );
    if (ok == true) {
      await _run(
          () => ref.read(bankListenerSetupProvider).revokeDevice(device.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tự động ghi nhận thanh toán'),
        actions: [
          IconButton(
              tooltip: 'Làm mới',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded))
        ],
      ),
      body: ref.watch(listenerStatusProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) =>
                Center(child: Text('Không đọc được trạng thái: ${userMessage(e)}')),
            data: (s) => s.supported
                ? _body(s)
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.phone_iphone_rounded,
                              size: 48,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant),
                          const SizedBox(height: 12),
                          const Text(
                            'Tính năng này chỉ có trên Android — iOS không cho ứng dụng đọc thông báo của ứng dụng '
                            'khác. Sau khi chuyển khoản, hãy bấm "Tôi đã chuyển khoản" như bình thường.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
    );
  }

  Widget _body(ListenerStatus s) {
    final bridge = ref.read(bankListenerBridgeProvider);
    final setup = ref.read(bankListenerSetupProvider);
    final profile = ref.watch(userProfileNotifierProvider).value;
    final isAdmin = profile?.isAdmin ?? false;
    final userId = profile?.id;
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;
    final otherDeviceHint = s.active ? payerQrHint(s) : null;
    final linkedElsewhere = s.registered && !s.needsReRegister && !s.linkedToMe;
    final health = _healthOf(s);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _StatusBanner(health: health, subtitle: _bannerSubtitle(health, s)),
        if (health == _Health.off) ...[
          const SizedBox(height: 12),
          FilledButton(
              onPressed: _busy ? null : _enable,
              child: const Text('Bật tính năng')),
        ],
        const SizedBox(height: 12),
        _CollapsibleSection(
          title: 'Chi tiết kỹ thuật',
          children: [
            _InfoLine('Quyền đọc thông báo',
                s.permissionGranted ? 'Đã cấp' : 'Chưa cấp'),
            _InfoLine('Thiết bị', s.registered ? 'Đã đăng ký' : 'Chưa đăng ký'),
            if (s.registered)
              _InfoLine('Tài khoản này',
                  s.linkedToMe ? 'Đã gắn với máy' : 'Chưa gắn'),
            _InfoLine(
              'Lần cuối thấy thông báo ngân hàng',
              s.lastBankSeenAt == null
                  ? 'Chưa từng'
                  : formatDateTimeForDisplay(s.lastBankSeenAt!),
            ),
            _InfoLine('Đang chờ gửi', '${s.pendingCount}'),
          ],
        ),
        // Spec Mục 12.2: hai tài khoản trên một máy — gắn thêm, không qua lại màn xin quyền. Chỉ là
        // một bước còn thiếu, không phải lỗi — tông "gợi ý" (vàng), không phải tông "cảnh báo" (đỏ).
        if (linkedElsewhere && s.permissionGranted && userId != null) ...[
          const SizedBox(height: 12),
          _Callout(
            'Máy này đang nghe cho tài khoản khác. Gắn thêm tài khoản bạn để tiền về tài khoản này cũng được '
            'tự ghi nhận — tài khoản kia vẫn giữ nguyên.',
            tone: _CalloutTone.suggestion,
            icon: Icons.link_rounded,
            actions: [
              (
                'Gắn tài khoản này',
                _busy ? null : () => _run(() => setup.enable(userId))
              )
            ],
          ),
        ],
        // Spec Mục 12.4: bị chủ động thu hồi thì phải người bấm; còn lại app tự khôi phục. Cả hai là
        // cảnh báo thật — sự kiện đang kẹt lại — nên giữ tông đỏ.
        if (s.reRegisterReason == 'DEVICE_REVOKED' && userId != null) ...[
          const SizedBox(height: 12),
          _Callout(
            'Thiết bị này đã bị thu hồi nên máy chủ từ chối mọi sự kiện từ nó. Sự kiện vẫn được giữ lại — '
            'nếu đây là máy của bạn, đăng ký lại để gửi tiếp.',
            actions: [
              (
                'Đăng ký lại',
                _busy ? null : () => _run(() => setup.enable(userId))
              )
            ],
          ),
        ] else if (s.needsReRegister && userId != null) ...[
          const SizedBox(height: 12),
          _Callout(
            'Máy chủ không nhận khoá hiện tại của máy này (khoá phía máy chủ vừa đổi, hoặc máy chủ không còn '
            'nhớ thiết bị). Ứng dụng sẽ tự khôi phục khi mở lại; sự kiện vẫn được giữ.',
            actions: [
              (
                'Khôi phục ngay',
                _busy ? null : () => _run(() => setup.syncOnAppStart(userId))
              )
            ],
          ),
        ],
        if (s.clockSkew) ...[
          const SizedBox(height: 12),
          const _Callout(
            'Giờ trên máy lệch quá 5 phút so với máy chủ và chưa tự bù được. Bật "Ngày và giờ tự động" '
            'trong cài đặt máy; sự kiện vẫn được giữ để gửi lại.',
          ),
        ],
        if (otherDeviceHint != null) ...[
          const SizedBox(height: 12),
          _Callout(otherDeviceHint,
              tone: _CalloutTone.suggestion, icon: Icons.smartphone_rounded),
        ],
        ...ref.watch(_pendingProvider).maybeWhen(
              data: (pending) => [
                for (final p in pending.where((p) => p.needsAttention)) ...[
                  const SizedBox(height: 12),
                  _Callout(
                    'Chưa gửi được lên máy chủ sau ${p.attempts} lần thử (mã ${p.refCode ?? '?'}) — vẫn tự thử lại, '
                    'tối đa mỗi giờ một lần. Không muốn chờ thì mở thanh toán đó và bấm "Tôi đã chuyển khoản".',
                    actions: [
                      (
                        'Gửi lại ngay',
                        _busy
                            ? null
                            : () => _run(() => bridge.flush(force: true))
                      ),
                      (
                        'Bỏ',
                        _busy
                            ? null
                            : () =>
                                _run(() => bridge.dropPending(p.fingerprint))
                      ),
                    ],
                  ),
                ],
              ],
              orElse: () => const <Widget>[],
            ),
        const _Heading('Kênh nghe'),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final (code, title, note, details) in _channels)
                  _ChannelTile(
                    title: title,
                    subtitle: note,
                    details: details,
                    value: s.channels.contains(code),
                    onChanged: !s.registered || _busy
                        ? null
                        : (on) => _run(
                              () => setup.applyChannels(on
                                  ? {...s.channels, code}
                                  : ({...s.channels}..remove(code))),
                            ),
                  ),
              ],
            ),
          ),
        ),
        const _Heading('Giữ cho tính năng chạy nền'),
        _Callout(
          autostartGuide(s.manufacturer),
          tone: _CalloutTone.suggestion,
          icon: Icons.battery_charging_full_rounded,
          actions: [('Mở cài đặt ứng dụng', bridge.openAppSettings)],
        ),
        const SizedBox(height: 12),
        _CollapsibleSection(
          title: 'Thiết bị đã đăng ký',
          children: [
            ref.watch(_devicesProvider).when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) =>
                      Text('Không tải được danh sách thiết bị: ${userMessage(e)}'),
                  data: (devices) => Column(
                    children: [
                      if (offline || devices.fromCache)
                        OfflineDataNote(savedAt: devices.savedAt, actionsNeedingNetwork: 'Thu hồi, gỡ tài khoản'),
                      for (final d in devices.data.where((d) => d.revokedAt == null))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(d.id == s.deviceId
                              ? '${d.label} (máy này)'
                              : d.label),
                          subtitle: Text(
                            d.lastUsedAt == null
                                ? 'Chưa gửi sự kiện nào'
                                : 'Gửi lần cuối ${formatDateTimeForDisplay(d.lastUsedAt!)}',
                          ),
                          trailing: d.id == s.deviceId && userId != null
                              ? PopupMenuButton<String>(
                                  tooltip: 'Tuỳ chọn thiết bị',
                                  enabled: !_busy && !offline,
                                  onSelected: (action) => action == 'unlink'
                                      ? _run(() => setup.unlink(userId))
                                      : _revoke(d),
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                        value: 'unlink',
                                        child:
                                            Text('Gỡ tài khoản này khỏi máy')),
                                    PopupMenuItem(
                                        value: 'revoke',
                                        child: Text(
                                            'Thu hồi thiết bị (mọi tài khoản)')),
                                  ],
                                )
                              : TextButton(
                                  onPressed: _busy || offline ? null : () => _revoke(d),
                                  child: const Text('Thu hồi')),
                        ),
                    ],
                  ),
                ),
          ],
        ),
        const SizedBox(height: 12),
        _CollapsibleSection(
          title: 'Nhật ký',
          children: [
            ref.watch(_logProvider).when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Không đọc được nhật ký: ${userMessage(e)}'),
                  data: (all) {
                    final log = [for (final e in all) if (e.visibleTo(userId)) e];
                    return log.isEmpty
                        ? const Text('Chưa có sự kiện nào.')
                        : Column(
                            children: [
                              for (final e in log.reversed)
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(listenerResultLabel(e.result)),
                                  subtitle: Text('${e.refCode ?? ''} · ${formatDateTimeForDisplay(e.at)}'),
                                ),
                            ],
                          );
                  },
                ),
          ],
        ),
        if (isAdmin) ..._sampling(s, bridge),
      ],
    );
  }

  /// Spec Mục 3.6 "Chế độ hứng mẫu": bỏ qua bước whitelist 10 phút, KHÔNG bỏ bước mã tham chiếu.
  List<Widget> _sampling(ListenerStatus s, BankListenerBridge bridge) {
    final until = s.samplingUntil;
    final sampling = until != null && until.isAfter(DateTime.now());
    return [
      const _Heading('Hứng mẫu (quản trị)'),
      const Text(
        'Tạm bỏ qua danh sách ngân hàng trong 10 phút để chép nguyên văn thông báo của một ngân hàng chưa có '
        'trong cấu hình. Vẫn chỉ giữ thông báo chứa mã giao dịch của nhóm, và không gửi gì lên máy chủ.',
      ),
      const SizedBox(height: 8),
      FilledButton.tonal(
        onPressed: sampling || _busy
            ? null
            : () => _run(() => bridge.startSampling(minutes: 10)),
        child: Text(sampling
            ? 'Đang hứng tới ${formatDateTimeForDisplay(until)}'
            : 'Hứng mẫu 10 phút'),
      ),
      ...ref.watch(_samplesProvider).maybeWhen(
            data: (samples) => [
              for (final m in samples.reversed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(m.text),
                  subtitle: Text(m.pkg),
                  trailing: IconButton(
                    tooltip: 'Chép',
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: m.text)),
                  ),
                ),
              if (samples.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _busy ? null : () => _run(bridge.clearSamples),
                    child: const Text('Xoá mẫu đã hứng'),
                  ),
                ),
            ],
            orElse: () => const <Widget>[],
          ),
    ];
  }
}

/// Điểm nhìn đầu tiên của màn: một câu duy nhất thay cho việc bắt người dùng tự suy ra trạng thái
/// từ nhiều dòng kỹ thuật rời rạc.
class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.health, required this.subtitle});

  final _Health health;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color bg, Color fg, IconData icon, String title) = switch (health) {
      _Health.good => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
          Icons.check_circle_rounded,
          'Đang bật và sẵn sàng',
        ),
      _Health.suggestion => (
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
          Icons.info_rounded,
          'Gần xong rồi',
        ),
      _Health.warning => (
          scheme.errorContainer,
          scheme.onErrorContainer,
          Icons.error_rounded,
          'Cần bạn làm gì đó',
        ),
      _Health.off => (
          scheme.surfaceContainerHighest,
          scheme.onSurfaceVariant,
          Icons.notifications_off_rounded,
          'Chưa bật tính năng',
        ),
    };
    return Card(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: fg, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w700,
                          fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(color: fg)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Khối nội dung thu gọn được, mặc định đóng — cho thứ chỉ người tò mò/cần debug mới cần mở ra
/// ("Chi tiết kỹ thuật", "Thiết bị đã đăng ký", "Nhật ký"), để màn không bị ngợp thông tin.
class _CollapsibleSection extends StatelessWidget {
  const _CollapsibleSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(text,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      );
}

class _InfoLine extends StatelessWidget {
  const _InfoLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(
                child: Text(label,
                    style: TextStyle(
                        color:
                            Theme.of(context).colorScheme.onSurfaceVariant))),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

/// Một hàng kênh nghe: cả hàng bấm được để bật/tắt (giữ đúng hành vi cũ của `CheckboxListTile`),
/// mô tả dài (riêng tư của SMS) chuyển vào bottom sheet thay vì nằm thẳng dưới mỗi dòng.
class _ChannelTile extends StatelessWidget {
  const _ChannelTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.details,
  });

  final String title;
  final String subtitle;
  final bool value;
  final String? details;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Row(
          children: [
            Checkbox(
                value: value,
                onChanged:
                    onChanged == null ? null : (v) => onChanged!(v ?? false)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title),
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: 12,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
            if (details != null)
              IconButton(
                tooltip: 'Xem chi tiết',
                icon: const Icon(Icons.info_outline_rounded, size: 20),
                onPressed: () => _showChannelDetails(context, title, details!),
              ),
          ],
        ),
      ),
    );
  }

  void _showChannelDetails(BuildContext context, String title, String details) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(details),
          ],
        ),
      ),
    );
  }
}

/// Hai tông: "gợi ý" (vàng, việc còn thiếu chứ không phải lỗi) và "cảnh báo" (đỏ, có gì đó thật sự
/// hỏng hoặc kẹt lại). Trộn chung một màu như bản cũ khiến người dùng hoảng dù có cái chỉ là gợi ý.
enum _CalloutTone { suggestion, warning }

class _Callout extends StatelessWidget {
  const _Callout(this.text,
      {this.tone = _CalloutTone.warning, this.icon, this.actions = const []});

  final String text;
  final _CalloutTone tone;
  final IconData? icon;
  final List<(String, VoidCallback?)> actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color bg, Color fg, IconData defaultIcon) = switch (tone) {
      _CalloutTone.suggestion => (
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
          Icons.lightbulb_rounded
        ),
      _CalloutTone.warning => (
          scheme.errorContainer,
          scheme.onErrorContainer,
          Icons.error_outline_rounded
        ),
    };
    return Card(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon ?? defaultIcon, size: 20, color: fg),
                const SizedBox(width: 8),
                Expanded(child: Text(text, style: TextStyle(color: fg))),
              ],
            ),
            if (actions.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final (label, onPressed) in actions)
                      TextButton(
                        onPressed: onPressed,
                        style: TextButton.styleFrom(foregroundColor: fg),
                        child: Text(label),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
