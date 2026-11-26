import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../data/bank_listener_api.dart';
import '../data/bank_listener_bridge.dart';

/// Ghép API và cầu Kotlin cho các thao tác cài đặt. Không gửi sự kiện nào — việc đó của Kotlin.
class BankListenerSetup {
  BankListenerSetup({required this.bridge, required this.api});

  final BankListenerBridge bridge;
  final BankListenerApi api;

  /// Bật cho tài khoản đang đăng nhập — nút cuối của luồng bật (spec Mục 3.4) và nút "Gắn tài khoản
  /// này" (Mục 12.2). Máy đã có thiết bị còn dùng được thì GẮN THÊM tài khoản vào đó, để các tài
  /// khoản khác trên cùng máy vẫn được nghe; không thì đăng ký thiết bị mới.
  Future<void> enable(String userId) async {
    var status = await bridge.status();
    // Khoá chủ đổi: cấp lại khoá cho CHÍNH thiết bị này, không đăng ký thêm — đăng ký thêm để lại bản cũ
    // còn hiệu lực, thành dòng trùng tên trong "Thiết bị đã đăng ký".
    if (status.reRegisterReason == 'BAD_SIGNATURE') {
      try {
        await _reissue(status);
        status = await bridge.status();
      } on Object catch (_) {
        // Tài khoản này chưa gắn vào thiết bị nên không được cấp lại → đăng ký mới bên dưới.
      }
    }
    if (status.registered && !status.needsReRegister) {
      await _link(status, userId);
    } else {
      final oldDeviceId = status.deviceId;
      await _registerNew(status, userId);
      if (oldDeviceId != null) {
        try {
          await api.revoke(oldDeviceId);
        } on Object catch (_) {
          // Bản cũ đã bị thu hồi / máy chủ đã quên / mình không gắn vào nó — không còn gì để dọn.
        }
      }
    }
    // QĐ-J: mặc định chỉ PUSH; SMS/EMAIL là opt-in riêng.
    await applyChannels(status.channels.isEmpty ? const {'PUSH'} : status.channels);
    await bridge.flush();
  }

  /// Chỉ package của kênh được tick mới vào whitelist của Kotlin (Mục 9.4).
  Future<void> applyChannels(Set<String> channels) async {
    final catalog = await api.catalog();
    await bridge.setWhitelist(
      channels: channels,
      packages: {
        for (final item in catalog)
          if (channels.contains(item.channel)) item.packageName
      },
      refCodePrefixes: await _refCodePrefixes(),
    );
  }

  /// Tiền tố mã tham chiếu cho bộ lọc Kotlin. Hỏi lỗi (mạng, server cũ chưa có endpoint) thì null —
  /// Kotlin giữ danh sách đã lưu, và whitelist vẫn cập nhật được.
  Future<Set<String>?> _refCodePrefixes() async {
    try {
      return await api.refCodePrefixes();
    } catch (_) {
      return null;
    }
  }

  /// Mở app là một mốc xả hàng đợi (Mục 3.5). Trước đó: tự khôi phục danh tính nếu server đã từ chối
  /// (Mục 12.4), đối chiếu tài khoản này còn gắn với máy không, và làm mới whitelist để ngân hàng
  /// admin vừa thêm có hiệu lực không cần phát hành lại ứng dụng. `userId` null = chưa tải xong hồ
  /// sơ — bỏ qua phần cần tài khoản.
  Future<void> syncOnAppStart(String? userId) async {
    var status = await bridge.status();
    if (!status.registered) return;
    if (userId != null) {
      if (await _recover(status, userId)) status = await bridge.status();
      await _syncLinked(status, userId);
    }
    await applyChannels(status.channels);
    await bridge.flush();
  }

  /// Đăng nhập thành công trên máy đã bật tính năng: tự gắn tài khoản này, đã gắn rồi thì thôi. Chỉ
  /// chạy lúc đăng nhập, không chạy mỗi lần mở app — nếu không, nút "Gỡ tài khoản này khỏi máy" bị
  /// gắn lại ngay lần mở sau. "Đã gắn" hỏi server (nguồn sự thật), không tin danh sách bên Kotlin.
  Future<void> linkOnLogin(String userId) async {
    final status = await bridge.status();
    if (!status.registered || status.needsReRegister) return;
    final mine = await api.listDevices();
    if (mine.any((d) => d.id == status.deviceId && d.revokedAt == null)) {
      if (!status.linkedUserIds.contains(userId)) await bridge.setLinkedUsers({...status.linkedUserIds, userId});
      return;
    }
    await _link(status, userId);
  }

  /// Gỡ RIÊNG tài khoản này khỏi máy — tài khoản khác vẫn được nghe.
  Future<void> unlink(String userId) async {
    final status = await bridge.status();
    await api.unlink(status.deviceId!);
    await bridge.setLinkedUsers({...status.linkedUserIds}..remove(userId));
  }

  /// Thu hồi CẢ thiết bị. Thu hồi chính máy này thì xoá luôn khoá bên Kotlin.
  Future<void> revokeDevice(String deviceId) async {
    final status = await bridge.status();
    await api.revoke(deviceId);
    if (status.deviceId == deviceId) await bridge.clearRegistration();
  }

  /// Mục 12.4. Trả true nếu đã làm gì đó. Bị chủ động thu hồi (DEVICE_REVOKED) thì KHÔNG tự làm —
  /// tự đăng ký lại sẽ mở lại quyền gửi cho kẻ đang cầm máy bị mất.
  Future<bool> _recover(ListenerStatus status, String userId) async {
    if (!status.permissionGranted) return false;
    switch (status.reRegisterReason) {
      case 'BAD_SIGNATURE':
        await _reissue(status);
        return true;
      case 'UNKNOWN_DEVICE':
        // Server đã quên thiết bị (và mọi liên kết) — tạo mới cho tài khoản đang đăng nhập.
        await _registerNew(status, userId);
        return true;
      default:
        return false;
    }
  }

  /// Danh sách tài khoản đã gắn bên Kotlin chỉ để hiển thị; server là nguồn sự thật cho tài khoản này.
  Future<void> _syncLinked(ListenerStatus status, String userId) async {
    final mine = await api.listDevices();
    final linkedOnServer = mine.any((d) => d.id == status.deviceId && d.revokedAt == null);
    if (linkedOnServer == status.linkedUserIds.contains(userId)) return;
    await bridge.setLinkedUsers(
      linkedOnServer ? {...status.linkedUserIds, userId} : ({...status.linkedUserIds}..remove(userId)),
    );
  }

  /// Gắn tài khoản vào thiết bị có sẵn: JWT chứng minh tài khoản đồng ý, chữ ký máy chứng minh yêu cầu
  /// xuất phát từ đúng máy giữ secret (Mục 12.2).
  Future<void> _link(ListenerStatus status, String userId) async {
    final proof = await bridge.signLink(userId);
    await api.link(status.deviceId!, proof);
    await bridge.setLinkedUsers({...status.linkedUserIds, userId});
  }

  /// Khoá chủ đổi: secret mới tính lại được cho CHÍNH thiết bị → giữ nguyên mọi tài khoản đã gắn.
  Future<void> _reissue(ListenerStatus status) async {
    final device = await api.reissue(status.deviceId!);
    await bridge.saveRegistration(
      baseUrl: AppConfig.apiBaseUrl,
      deviceId: device.deviceId,
      deviceSecret: device.deviceSecret,
    );
  }

  Future<void> _registerNew(ListenerStatus status, String userId) async {
    final label = '${status.manufacturer} ${status.model}'.trim();
    final device = await api.register(label.isEmpty ? 'Android' : label);
    await bridge.saveRegistration(
      baseUrl: AppConfig.apiBaseUrl,
      deviceId: device.deviceId,
      deviceSecret: device.deviceSecret,
    );
    await bridge.setLinkedUsers({userId});
  }
}

final bankListenerSetupProvider = Provider<BankListenerSetup>(
  (ref) => BankListenerSetup(bridge: ref.watch(bankListenerBridgeProvider), api: ref.watch(bankListenerApiProvider)),
);
