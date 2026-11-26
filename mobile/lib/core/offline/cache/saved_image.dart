import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../logging/app_logger.dart';
import 'network_status.dart';
import 'offline_providers.dart';

/// Tải byte ảnh từ URL công khai (Cloudinary). Dio riêng, không qua `dioProvider` để không
/// gửi token đăng nhập sang máy chủ ảnh. Override trong test.
final imageDownloaderProvider = Provider<Future<Uint8List> Function(String url)>((ref) {
  final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 20)));
  return (url) async {
    final response = await dio.get<List<int>>(thumbnailUrl(url), options: Options(responseType: ResponseType.bytes));
    return Uint8List.fromList(response.data!);
  };
});

/// Ảnh Cloudinary thì xin bản 256px: ảnh gốc có thể tới 5MB, mà Hive nạp cả box vào RAM.
String thumbnailUrl(String url) => url.contains('res.cloudinary.com') && url.contains('/image/upload/')
    ? url.replaceFirst('/image/upload/', '/image/upload/w_256,h_256,c_limit/')
    : url;

/// Ảnh (logo, ảnh đại diện) lưu trong [box]/[key] dạng `{url, data}` để hiện được khi offline.
///
/// - [url] null/rỗng: đã biết là không có ảnh → xóa bản lưu.
/// - Bản lưu cùng URL: dùng luôn, không tải lại (đổi ảnh = Cloudinary cấp URL mới).
/// - Khác URL: tải về rồi ghi đè. Lỗi (offline) thì trả null để UI lùi về `NetworkImage`;
///   có mạng lại thì thử tải lần nữa.
///
/// Không bao giờ ném lỗi: ảnh chỉ là trang trí, không được chặn màn hình.
Future<Uint8List?> loadSavedImage(Ref ref, {required String box, required String key, required String? url}) async {
  ref.refetchOnReconnect();
  try {
    final store = ref.watch(localStoreProvider);
    if (url == null || url.isEmpty) {
      await store.deleteAll(box, [key]);
      return null;
    }
    final saved = await store.get(box, key);
    if (saved != null && saved['url'] == url) return base64Decode(saved['data'] as String);

    final bytes = await ref.read(imageDownloaderProvider)(url);
    await store.putAll(box, {
      key: {'url': url, 'data': base64Encode(bytes)},
    });
    return bytes;
  } catch (e) {
    AppLogger.warning('Không lấy được ảnh lưu trên máy ($key): $e', context: 'SavedImage');
    return null;
  }
}

/// Ảnh hiển thị: bản lưu trên máy (chạy cả khi offline) nếu có, không thì tải từ [url].
ImageProvider savedOrNetworkImage(Uint8List? saved, String url) =>
    saved != null ? MemoryImage(saved) : NetworkImage(url) as ImageProvider;
