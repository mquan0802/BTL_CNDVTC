import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../profile/presentation/user_profile_notifier.dart';

DateTime? _time(Object? millis) => millis is int && millis > 0 ? DateTime.fromMillisecondsSinceEpoch(millis) : null;

/// Trạng thái THẬT của listener trên máy này, hỏi Kotlin mỗi lần cần (spec Mục 9.5 — không tin cờ
/// tự nhớ: quyền có thể mất mà ứng dụng không được báo).
class ListenerStatus {
  const ListenerStatus({
    required this.supported,
    required this.permissionGranted,
    this.deviceId,
    this.lastBankSeenAt,
    this.pendingCount = 0,
    this.attentionCount = 0,
    this.reRegisterReason,
    this.linkedUserIds = const {},
    this.currentUserId,
    this.clockSkew = false,
    this.channels = const {},
    this.samplingUntil,
    this.manufacturer = '',
    this.model = '',
  });

  /// iOS (và máy chạy test): không có API đọc thông báo của ứng dụng khác (spec Mục 3.7).
  static const unsupported = ListenerStatus(supported: false, permissionGranted: false);

  factory ListenerStatus.fromMap(Map<Object?, Object?> m) => ListenerStatus(
        supported: true,
        permissionGranted: m['permissionGranted'] == true,
        deviceId: m['deviceId'] as String?,
        lastBankSeenAt: _time(m['lastBankSeenAt']),
        pendingCount: m['pendingCount'] as int? ?? 0,
        attentionCount: m['attentionCount'] as int? ?? 0,
        reRegisterReason: m['reRegisterReason'] as String?,
        linkedUserIds: {...(m['linkedUserIds'] as List<Object?>? ?? const []).cast<String>()},
        clockSkew: m['clockSkew'] == true,
        channels: {...(m['channels'] as List<Object?>? ?? const []).cast<String>()},
        samplingUntil: _time(m['samplingUntil']),
        manufacturer: m['manufacturer'] as String? ?? '',
        model: m['model'] as String? ?? '',
      );

  final bool supported;
  final bool permissionGranted;
  final String? deviceId;
  final DateTime? lastBankSeenAt;
  final int pendingCount;
  final int attentionCount;

  /// errorCode của 401 danh tính gần nhất: BAD_SIGNATURE / UNKNOWN_DEVICE (app tự khôi phục) hoặc
  /// DEVICE_REVOKED (phải người bấm) — spec Mục 12.4. null = ổn.
  final String? reRegisterReason;

  /// Tài khoản đã gắn vào thiết bị của máy này (Mục 12.2).
  final Set<String> linkedUserIds;

  /// Tài khoản đang đăng nhập — `listenerStatusProvider` điền vào; Kotlin không biết.
  final String? currentUserId;
  final bool clockSkew;
  final Set<String> channels;
  final DateTime? samplingUntil;
  final String manufacturer;
  final String model;

  bool get registered => deviceId != null;

  bool get needsReRegister => reRegisterReason != null;

  bool get linkedToMe => currentUserId != null && linkedUserIds.contains(currentUserId);

  /// "Máy này đang nghe cho TÔI": quyền thật đang bật, đã đăng ký, đã gắn tài khoản đang đăng nhập,
  /// có ít nhất một kênh, server còn nhận chữ ký.
  bool get active => permissionGranted && registered && linkedToMe && channels.isNotEmpty && !needsReRegister;

  ListenerStatus forUser(String? userId) => ListenerStatus(
        supported: supported,
        permissionGranted: permissionGranted,
        deviceId: deviceId,
        lastBankSeenAt: lastBankSeenAt,
        pendingCount: pendingCount,
        attentionCount: attentionCount,
        reRegisterReason: reRegisterReason,
        linkedUserIds: linkedUserIds,
        currentUserId: userId,
        clockSkew: clockSkew,
        channels: channels,
        samplingUntil: samplingUntil,
        manufacturer: manufacturer,
        model: model,
      );
}

/// Bằng chứng yêu cầu gắn tài khoản xuất phát từ máy giữ secret: chữ ký trên `link:<userId>` (Mục 12.2).
class LinkProof {
  const LinkProof({required this.deviceId, required this.timestamp, required this.signature});

  final String deviceId;
  final String timestamp;
  final String signature;
}

class ListenerLogEntry {
  const ListenerLogEntry({
    required this.at,
    required this.pkg,
    required this.refCode,
    required this.result,
    this.userIds = const {},
  });

  factory ListenerLogEntry.fromMap(Map<Object?, Object?> m) => ListenerLogEntry(
        at: DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
        pkg: m['pkg'] as String,
        refCode: m['refCode'] as String?,
        result: m['result'] as String,
        // Dòng ghi trước Mục 12.2 không có trường này.
        userIds: {...(m['userIds'] as List<Object?>? ?? const []).cast<String>()},
      );

  final DateTime at;
  final String pkg;
  final String? refCode;

  /// `outcome` (2xx) hoặc `errorCode` (4xx) của server, hoặc `GAVE_UP` do máy tự đặt sau 10 lần.
  final String result;

  /// Người trả và người nhận của thanh toán mang mã này (server tra từ mã tham chiếu, Mục 12.2).
  final Set<String> userIds;

  /// Chỉ hiện cho người trong thanh toán: hai người dùng chung máy không thấy giao dịch của nhau. Dòng
  /// không xác định được chủ (mã lạ, không ai liên quan, dòng ghi trước bản sửa) không hiện cho ai.
  bool visibleTo(String? userId) => userId != null && userIds.contains(userId);
}

class PendingBankEvent {
  const PendingBankEvent({
    required this.fingerprint,
    required this.pkg,
    required this.postedAt,
    required this.attempts,
    required this.needsAttention,
    required this.refCode,
  });

  factory PendingBankEvent.fromMap(Map<Object?, Object?> m) => PendingBankEvent(
        fingerprint: m['fingerprint'] as String,
        pkg: m['pkg'] as String,
        postedAt: DateTime.fromMillisecondsSinceEpoch(m['postedAt'] as int),
        attempts: m['attempts'] as int,
        needsAttention: m['needsAttention'] == true,
        refCode: m['refCode'] as String?,
      );

  final String fingerprint;
  final String pkg;
  final DateTime postedAt;
  final int attempts;
  final bool needsAttention;
  final String? refCode;
}

class CapturedSample {
  const CapturedSample({required this.at, required this.pkg, required this.text});

  factory CapturedSample.fromMap(Map<Object?, Object?> m) => CapturedSample(
        at: DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
        pkg: m['pkg'] as String,
        text: m['text'] as String,
      );

  final DateTime at;
  final String pkg;
  final String text;
}

/// Gọi `ListenerBridge.kt`. Dart không có đường gửi sự kiện nào — chỉ cài đặt và đọc để hiển thị.
class BankListenerBridge {
  const BankListenerBridge();

  static const _channel = MethodChannel('vn.edu.hvnh.group_expense/bank_listener');

  // kIsWeb trước: dart:io không tồn tại trên web, đụng tới Platform ở đó ném thẳng
  // UnsupportedError (Platform._operatingSystem) thay vì trả false như mọi nền tảng khác.
  bool get isSupported => !kIsWeb && Platform.isAndroid;

  Future<ListenerStatus> status() async {
    if (!isSupported) return ListenerStatus.unsupported;
    return ListenerStatus.fromMap((await _channel.invokeMapMethod<Object?, Object?>('status'))!);
  }

  Future<void> openPermissionSettings() => _channel.invokeMethod<void>('openPermissionSettings');

  Future<void> openAppSettings() => _channel.invokeMethod<void>('openAppSettings');

  Future<void> saveRegistration({required String baseUrl, required String deviceId, required String deviceSecret}) =>
      _channel.invokeMethod<void>(
        'saveRegistration',
        {'baseUrl': baseUrl, 'deviceId': deviceId, 'deviceSecret': deviceSecret},
      );

  Future<void> clearRegistration() => _channel.invokeMethod<void>('clearRegistration');

  /// `refCodePrefixes` null = không hỏi được server — Kotlin giữ danh sách đã lưu.
  Future<void> setWhitelist({required Set<String> channels, required Set<String> packages, Set<String>? refCodePrefixes}) =>
      _channel.invokeMethod<void>('setWhitelist', {
        'channels': channels.toList(),
        'packages': packages.toList(),
        if (refCodePrefixes != null) 'refCodePrefixes': refCodePrefixes.toList(),
      });

  /// `force` = nút "Gửi lại ngay": bỏ qua giờ chờ giãn cách (Mục 12.5).
  Future<void> flush({bool force = false}) => _channel.invokeMethod<void>('flush', {'force': force});

  Future<LinkProof> signLink(String userId) async {
    final m = (await _channel.invokeMapMethod<Object?, Object?>('signLink', {'userId': userId}))!;
    return LinkProof(
      deviceId: m['deviceId'] as String,
      timestamp: m['timestamp'] as String,
      signature: m['signature'] as String,
    );
  }

  Future<void> setLinkedUsers(Set<String> userIds) =>
      _channel.invokeMethod<void>('setLinkedUsers', {'userIds': userIds.toList()});

  Future<List<ListenerLogEntry>> readLog() => _list('readLog', ListenerLogEntry.fromMap);

  Future<List<PendingBankEvent>> readPending() => _list('readPending', PendingBankEvent.fromMap);

  Future<void> dropPending(String fingerprint) =>
      _channel.invokeMethod<void>('dropPending', {'fingerprint': fingerprint});

  Future<void> startSampling({required int minutes}) =>
      _channel.invokeMethod<void>('startSampling', {'minutes': minutes});

  Future<List<CapturedSample>> readSamples() => _list('readSamples', CapturedSample.fromMap);

  Future<void> clearSamples() => _channel.invokeMethod<void>('clearSamples');

  Future<List<T>> _list<T>(String method, T Function(Map<Object?, Object?>) parse) async => [
        for (final m in await _channel.invokeListMethod<Map<Object?, Object?>>(method) ?? const <Map<Object?, Object?>>[])
          parse(m),
      ];
}

final bankListenerBridgeProvider = Provider<BankListenerBridge>((ref) => const BankListenerBridge());

/// Hỏi lại mỗi lần màn được dựng (autoDispose) — ponytail (spec Mục 9.5): không cache qua phiên,
/// phép hỏi rẻ và mỗi màn chỉ hỏi một lần mỗi lần mở. Kèm tài khoản đang đăng nhập để biết máy
/// có đang nghe cho chính người này không (Mục 12.2).
final listenerStatusProvider = FutureProvider.autoDispose<ListenerStatus>((ref) async {
  final bridge = ref.watch(bankListenerBridgeProvider);
  if (!bridge.isSupported) return ListenerStatus.unsupported;
  final userId = ref.watch(userProfileNotifierProvider).value?.id;
  return (await bridge.status()).forUser(userId);
});
