import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import 'bank_listener_bridge.dart';

/// Một dòng của `GET /bank-rules/packages` — Dart chỉ dùng để dựng whitelist theo kênh (QĐ-J).
class BankCatalogItem {
  const BankCatalogItem({required this.code, required this.label, required this.channel, required this.packageName});

  factory BankCatalogItem.fromJson(Map<String, dynamic> json) => BankCatalogItem(
        code: json['code'] as String,
        label: json['label'] as String,
        channel: json['channel'] as String,
        packageName: json['packageName'] as String,
      );

  final String code;
  final String label;
  final String channel;
  final String packageName;
}

class ListenerDevice {
  const ListenerDevice({
    required this.id,
    required this.label,
    required this.createdAt,
    required this.lastUsedAt,
    required this.revokedAt,
  });

  factory ListenerDevice.fromJson(Map<String, dynamic> json) => ListenerDevice(
        id: json['id'] as String,
        label: json['label'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        lastUsedAt: json['lastUsedAt'] == null ? null : DateTime.parse(json['lastUsedAt'] as String),
        revokedAt: json['revokedAt'] == null ? null : DateTime.parse(json['revokedAt'] as String),
      );

  final String id;
  final String label;
  final DateTime createdAt;
  final DateTime? lastUsedAt;
  final DateTime? revokedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'createdAt': createdAt.toIso8601String(),
        'lastUsedAt': lastUsedAt?.toIso8601String(),
        'revokedAt': revokedAt?.toIso8601String(),
      };
}

/// `deviceSecret` server trả DUY NHẤT một lần — đưa thẳng xuống Kotlin, Dart không giữ lại.
class RegisteredDevice {
  const RegisteredDevice({required this.deviceId, required this.deviceSecret});

  final String deviceId;
  final String deviceSecret;
}

class BankListenerApi {
  BankListenerApi({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<RegisteredDevice> register(String label) async {
    final response = await _dio.post<Map<String, dynamic>>('/listener-devices', data: {'label': label});
    final data = response.data!['data'] as Map<String, dynamic>;
    return RegisteredDevice(deviceId: data['deviceId'] as String, deviceSecret: data['deviceSecret'] as String);
  }

  Future<List<ListenerDevice>> listDevices() async {
    final response = await _dio.get<Map<String, dynamic>>('/listener-devices');
    return [
      for (final e in response.data!['data'] as List<dynamic>) ListenerDevice.fromJson(e as Map<String, dynamic>),
    ];
  }

  /// Thu hồi CẢ thiết bị — mọi tài khoản đã gắn.
  Future<void> revoke(String deviceId) async {
    await _dio.delete<void>('/listener-devices/$deviceId');
  }

  /// Gắn tài khoản đang đăng nhập vào thiết bị có sẵn (spec Mục 12.2).
  Future<void> link(String deviceId, LinkProof proof) async {
    await _dio.post<void>(
      '/listener-devices/$deviceId/link',
      data: {'timestamp': proof.timestamp, 'signature': proof.signature},
    );
  }

  /// Gỡ RIÊNG tài khoản đang đăng nhập khỏi thiết bị.
  Future<void> unlink(String deviceId) async {
    await _dio.delete<void>('/listener-devices/$deviceId/link');
  }

  /// Cấp lại secret cho chính thiết bị sau khi khoá chủ server đổi (Mục 12.4).
  Future<RegisteredDevice> reissue(String deviceId) async {
    final response = await _dio.post<Map<String, dynamic>>('/listener-devices/$deviceId/reissue');
    final data = response.data!['data'] as Map<String, dynamic>;
    return RegisteredDevice(deviceId: data['deviceId'] as String, deviceSecret: data['deviceSecret'] as String);
  }

  Future<List<BankCatalogItem>> catalog() async {
    final response = await _dio.get<Map<String, dynamic>>('/bank-rules/packages');
    return [
      for (final e in response.data!['data'] as List<dynamic>) BankCatalogItem.fromJson(e as Map<String, dynamic>),
    ];
  }

  /// Tiền tố mã tham chiếu bộ lọc Kotlin phải nhận diện — gồm cả tiền tố cũ (REF_CODE_PREFIX đổi được).
  Future<Set<String>> refCodePrefixes() async {
    final response = await _dio.get<Map<String, dynamic>>('/bank-rules/ref-code-prefixes');
    final data = response.data!['data'] as Map<String, dynamic>;
    return {...(data['prefixes'] as List<dynamic>).cast<String>()};
  }
}

final bankListenerApiProvider = Provider<BankListenerApi>((ref) => BankListenerApi(dio: ref.watch(dioProvider)));
