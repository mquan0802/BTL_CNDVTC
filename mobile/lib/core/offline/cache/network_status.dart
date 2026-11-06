import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../network/dio_client.dart';
import 'offline_providers.dart';

enum NetworkStatus { online, offline }

class NetworkStatusNotifier extends Notifier<NetworkStatus> {
  @override
  NetworkStatus build() => NetworkStatus.online;

  void set(NetworkStatus status) {
    if (state != status) state = status;
  }
}

final networkStatusProvider = NotifierProvider<NetworkStatusNotifier, NetworkStatus>(NetworkStatusNotifier.new);

/// Máy có nối mạng (Wi-Fi/di động) hay không — KHÔNG phải server có sống hay không.
/// Phát trạng thái hiện tại trước, rồi mỗi khi mạng đổi.
final connectivityChangesProvider = Provider<Stream<bool>>((ref) => _connectivityStream());

Stream<bool> _connectivityStream() async* {
  final connectivity = Connectivity();
  bool hasConnection(List<ConnectivityResult> results) => results.any((r) => r != ConnectivityResult.none);
  yield hasConnection(await connectivity.checkConnectivity());
  yield* connectivity.onConnectivityChanged.map(hasConnection);
}

/// Máy có mạng hay không. Thanh "Ngoại tuyến" chỉ hiện khi giá trị này là false —
/// server không phản hồi thì máy vẫn "có mạng" và app vẫn đọc dữ liệu cục bộ bình thường.
class DeviceOnlineNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool online) {
    if (state != online) state = online;
  }
}

final deviceOnlineProvider = NotifierProvider<DeviceOnlineNotifier, bool>(DeviceOnlineNotifier.new);

const connectionHeartbeatInterval = Duration(seconds: 20);

/// Khi đang offline, hỏi máy chủ định kỳ xem đã có mạng chưa. Thăm dò thành công thì báo
/// có mạng một lần rồi dừng. Không dùng `connectivity_plus` vì nó chỉ biết máy có nối
/// mạng, không biết có ra được internet.
class ConnectionHeartbeat {
  ConnectionHeartbeat({
    required Future<bool> Function() probe,
    required void Function() onReachable,
    Duration interval = connectionHeartbeatInterval,
  })  : _probe = probe,
        _onReachable = onReachable,
        _interval = interval;

  final Future<bool> Function() _probe;
  final void Function() _onReachable;
  final Duration _interval;
  Timer? _timer;
  bool _probing = false;

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(_interval, (_) => _tick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _tick() async {
    if (_probing) return;
    _probing = true;
    try {
      if (await _probe()) {
        stop();
        _onReachable();
      }
    } finally {
      _probing = false;
    }
  }
}

/// Chỉ chạy khi máy có mạng nhưng server đang offline: thăm dò `/health` mỗi 20 giây.
/// Máy mất mạng thì thăm dò vô ích; khi mạng về, provider này được tạo lại và thăm dò tiếp.
/// Request thành công thì `NetworkStatusInterceptor` đã chuyển sang online, nên mọi luồng đồng bộ tự chạy lại.
final connectionHeartbeatProvider = Provider.autoDispose<void>((ref) {
  if (!ref.watch(deviceOnlineProvider)) return;
  if (ref.watch(networkStatusProvider) != NetworkStatus.offline) return;
  final dio = ref.watch(dioProvider);
  final heartbeat = ConnectionHeartbeat(
    probe: () async {
      try {
        await dio.get<dynamic>('/health');
        return true;
      } on Object {
        return false;
      }
    },
    onReachable: () => ref.read(networkStatusProvider.notifier).set(NetworkStatus.online),
  )..start();
  ref.onDispose(heartbeat.stop);
});

/// Cập nhật trạng thái mạng theo kết quả request thật.
class NetworkStatusInterceptor extends Interceptor {
  NetworkStatusInterceptor(this._report);

  final void Function(NetworkStatus) _report;

  static const _offlineTypes = {
    DioExceptionType.connectionError,
    DioExceptionType.connectionTimeout,
    DioExceptionType.sendTimeout,
    DioExceptionType.receiveTimeout,
  };

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    _report(NetworkStatus.online);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _report(_offlineTypes.contains(err.type) ? NetworkStatus.offline : NetworkStatus.online);
    handler.next(err);
  }
}

/// Số liệu của nhóm là "tạm tính" khi đang ngoại tuyến hoặc lượt đồng bộ gần nhất thất bại.
final isProvisionalProvider = Provider.autoDispose.family<bool, String>((ref, groupId) {
  final offline = ref.watch(networkStatusProvider) == NetworkStatus.offline;
  final failed = ref.watch(groupSyncMetaProvider(groupId)).value?.lastSyncFailed ?? false;
  return offline || failed;
});

/// Hai lý do một thao tác ghi không gửi được lúc này: máy thật sự mất mạng, hay máy
/// có mạng nhưng máy chủ không với tới được. Cả hai đều khiến thao tác phải vào hàng
/// đợi, nhưng người dùng cần thông báo khác nhau — không gộp chung thành "mất mạng"
/// (spec G3-7, phát hiện sau khi nghiệm thu: BE chết mà máy vẫn có mạng vẫn báo nhầm
/// "cần có mạng").
enum ConnectivityState { online, deviceOffline, serverDown }

final connectivityStateProvider = Provider.autoDispose<ConnectivityState>((ref) {
  if (!ref.watch(deviceOnlineProvider)) return ConnectivityState.deviceOffline;
  if (ref.watch(networkStatusProvider) == NetworkStatus.offline) return ConnectivityState.serverDown;
  return ConnectivityState.online;
});

/// Tăng mỗi lần chuyển từ mất kết nối (máy mất mạng hoặc máy chủ không với tới) sang có kết nối.
/// Tự theo dõi [connectivityStateProvider] nên không cần ai gọi.
class ReconnectTick extends Notifier<int> {
  @override
  int build() {
    ref.listen(connectivityStateProvider, (previous, next) {
      if (previous != null && previous != ConnectivityState.online && next == ConnectivityState.online) state++;
    });
    return 0;
  }
}

final reconnectTickProvider = NotifierProvider<ReconnectTick, int>(ReconnectTick.new);

extension RefetchOnReconnect on Ref {
  /// Gọi đầu provider tải từ mạng: có mạng lại thì tự tải lại — kể cả khi lần trước lỗi vì mất mạng.
  void refetchOnReconnect() => watch(reconnectTickProvider);
}
