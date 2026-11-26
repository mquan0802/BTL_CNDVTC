import 'package:dio/dio.dart';
import 'package:group_expense/features/bank_listener/data/bank_listener_api.dart';
import 'package:group_expense/features/bank_listener/data/bank_listener_bridge.dart';

/// Máy đã bật đủ cho tài khoản 'u': quyền, đăng ký, đã gắn 'u', kênh PUSH, đã từng thấy thông báo ngân hàng.
final kActiveStatus = ListenerStatus(
  supported: true,
  permissionGranted: true,
  deviceId: 'dev-1',
  linkedUserIds: const {'u'},
  currentUserId: 'u',
  channels: const {'PUSH'},
  lastBankSeenAt: DateTime(2026, 10, 1),
  manufacturer: 'Xiaomi',
  model: 'Redmi Note 12',
);

/// Cầu giả: trạng thái đặt tay qua [current], mọi lời gọi ghi vào [calls].
class FakeBankListenerBridge extends BankListenerBridge {
  FakeBankListenerBridge([this.current = const ListenerStatus(supported: true, permissionGranted: false)]);

  ListenerStatus current;
  final calls = <String>[];
  Map<String, String>? savedRegistration;
  Set<String>? whitelistChannels;
  Set<String>? whitelistPackages;
  Set<String>? refCodePrefixes;
  Set<String>? linkedUsers;
  List<ListenerLogEntry> log = const [];
  List<PendingBankEvent> pending = const [];
  List<CapturedSample> samples = const [];

  @override
  bool get isSupported => current.supported;

  @override
  Future<ListenerStatus> status() async => current;

  @override
  Future<void> openPermissionSettings() async => calls.add('openPermissionSettings');

  @override
  Future<void> openAppSettings() async => calls.add('openAppSettings');

  /// Như Kotlin thật: lưu đăng ký thì xoá lý do chờ khôi phục; ghi danh sách gắn thì trạng thái đổi theo.
  ListenerStatus _copy({String? deviceId, Set<String>? linked, bool clearReason = false}) => ListenerStatus(
        supported: current.supported,
        permissionGranted: current.permissionGranted,
        deviceId: deviceId ?? current.deviceId,
        lastBankSeenAt: current.lastBankSeenAt,
        pendingCount: current.pendingCount,
        attentionCount: current.attentionCount,
        reRegisterReason: clearReason ? null : current.reRegisterReason,
        linkedUserIds: linked ?? current.linkedUserIds,
        currentUserId: current.currentUserId,
        clockSkew: current.clockSkew,
        channels: current.channels,
        samplingUntil: current.samplingUntil,
        manufacturer: current.manufacturer,
        model: current.model,
      );

  @override
  Future<void> saveRegistration({required String baseUrl, required String deviceId, required String deviceSecret}) async {
    calls.add('saveRegistration');
    savedRegistration = {'baseUrl': baseUrl, 'deviceId': deviceId, 'deviceSecret': deviceSecret};
    current = _copy(deviceId: deviceId, clearReason: true);
  }

  @override
  Future<void> clearRegistration() async => calls.add('clearRegistration');

  @override
  Future<void> setWhitelist({
    required Set<String> channels,
    required Set<String> packages,
    Set<String>? refCodePrefixes,
  }) async {
    calls.add('setWhitelist');
    whitelistChannels = channels;
    whitelistPackages = packages;
    this.refCodePrefixes = refCodePrefixes;
  }

  @override
  Future<void> flush({bool force = false}) async => calls.add(force ? 'flush force' : 'flush');

  @override
  Future<LinkProof> signLink(String userId) async {
    calls.add('signLink $userId');
    return LinkProof(deviceId: current.deviceId!, timestamp: '1760600000', signature: 'sig-$userId');
  }

  @override
  Future<void> setLinkedUsers(Set<String> userIds) async {
    calls.add('setLinkedUsers');
    linkedUsers = userIds;
    current = _copy(linked: userIds);
  }

  @override
  Future<List<ListenerLogEntry>> readLog() async => log;

  @override
  Future<List<PendingBankEvent>> readPending() async => pending;

  @override
  Future<void> dropPending(String fingerprint) async => calls.add('dropPending $fingerprint');

  @override
  Future<void> startSampling({required int minutes}) async => calls.add('startSampling $minutes');

  @override
  Future<List<CapturedSample>> readSamples() async => samples;

  @override
  Future<void> clearSamples() async => calls.add('clearSamples');
}

class FakeBankListenerApi extends BankListenerApi {
  FakeBankListenerApi() : super(dio: Dio());

  final registeredLabels = <String>[];
  final revoked = <String>[];
  final linked = <String>[];
  final unlinked = <String>[];
  final reissued = <String>[];
  List<ListenerDevice> devices = const [];

  static const catalogItems = [
    BankCatalogItem(code: 'MB_PUSH', label: 'MB Bank', channel: 'PUSH', packageName: 'com.mbmobile'),
    BankCatalogItem(code: 'SMS_GG', label: 'Tin nhắn', channel: 'SMS', packageName: 'com.google.android.apps.messaging'),
    BankCatalogItem(code: 'GMAIL', label: 'Gmail', channel: 'EMAIL', packageName: 'com.google.android.gm'),
  ];

  /// Mã thiết bị mới mà `register` cấp — đặt khác 'dev-1' khi máy đã có bản cũ.
  String nextDeviceId = 'dev-1';

  @override
  Future<RegisteredDevice> register(String label) async {
    registeredLabels.add(label);
    return RegisteredDevice(deviceId: nextDeviceId, deviceSecret: 'secret-1');
  }

  Object? devicesError;

  @override
  Future<List<ListenerDevice>> listDevices() async {
    final error = devicesError;
    if (error != null) throw error;
    return devices;
  }

  @override
  Future<void> revoke(String deviceId) async => revoked.add(deviceId);

  @override
  Future<void> link(String deviceId, LinkProof proof) async => linked.add('$deviceId ${proof.signature}');

  @override
  Future<void> unlink(String deviceId) async => unlinked.add(deviceId);

  Object? reissueError;

  @override
  Future<RegisteredDevice> reissue(String deviceId) async {
    final error = reissueError;
    if (error != null) throw error;
    reissued.add(deviceId);
    return RegisteredDevice(deviceId: deviceId, deviceSecret: 'secret-2');
  }

  @override
  Future<List<BankCatalogItem>> catalog() async => catalogItems;

  Set<String> prefixes = {'BTL'};
  Object? prefixesError;

  @override
  Future<Set<String>> refCodePrefixes() async {
    final error = prefixesError;
    if (error != null) throw error;
    return prefixes;
  }
}
