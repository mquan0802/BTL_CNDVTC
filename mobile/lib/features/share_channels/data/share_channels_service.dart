import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

/// Một kênh chia sẻ liên kết kết bạn. Hành vi nằm trong dữ liệu do admin cấu
/// hình (`launchType` + `urlTemplate`), app không viết cứng theo `key`.
class ShareChannel {
  const ShareChannel({
    required this.id,
    required this.key,
    required this.label,
    required this.iconUrl,
    required this.launchType,
    required this.urlTemplate,
    required this.enabled,
    required this.sortOrder,
  });

  static const launchTypes = ['url_template', 'copy_then_open', 'system_share'];

  final String id;
  final String key;
  final String label;
  final String? iconUrl;
  final String launchType;
  final String? urlTemplate;
  final bool enabled;
  final int sortOrder;

  factory ShareChannel.fromJson(Map<String, dynamic> json) {
    return ShareChannel(
      id: json['id'] as String,
      key: json['key'] as String,
      label: json['label'] as String,
      iconUrl: json['iconUrl'] as String?,
      launchType: json['launchType'] as String,
      urlTemplate: json['urlTemplate'] as String?,
      enabled: json['enabled'] as bool? ?? true,
      sortOrder: json['sortOrder'] as int? ?? 0,
    );
  }

  /// URL cần mở cho [link]; `null` nếu kênh không có mẫu URL hoặc mẫu admin nhập sai cú pháp
  /// (người gọi lùi về share sheet hệ điều hành thay vì văng lỗi).
  Uri? buildUri(String link) {
    final template = urlTemplate;
    if (template == null || template.isEmpty) return null;
    return Uri.tryParse(template.replaceAll('{link}', Uri.encodeComponent(link)));
  }
}

class ShareChannelsService {
  ShareChannelsService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<List<ShareChannel>> getEnabled() => _getList('/share-channels');

  Future<List<ShareChannel>> adminListAll() => _getList('/admin/share-channels');

  Future<ShareChannel> adminCreate(Map<String, dynamic> body) async {
    final response = await _dio.post<Map<String, dynamic>>('/admin/share-channels', data: body);
    return ShareChannel.fromJson(_data(response) as Map<String, dynamic>);
  }

  Future<ShareChannel> adminUpdate(String id, Map<String, dynamic> body) async {
    final response = await _dio.patch<Map<String, dynamic>>('/admin/share-channels/$id', data: body);
    return ShareChannel.fromJson(_data(response) as Map<String, dynamic>);
  }

  Future<List<ShareChannel>> _getList(String path) async {
    final data = _data(await _dio.get<Map<String, dynamic>>(path));
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(ShareChannel.fromJson).toList();
  }

  Object? _data(Response<Map<String, dynamic>> response) => response.data?['data'];
}

final shareChannelsServiceProvider = Provider<ShareChannelsService>((ref) {
  return ShareChannelsService(dio: ref.watch(dioProvider));
});
