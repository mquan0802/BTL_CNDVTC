import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/saved_image.dart';
import '../../../core/offline/storage/local_store.dart';
import '../domain/app_settings.dart';

class AppSettingsService {
  AppSettingsService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// Công khai — gọi được ở màn đăng nhập.
  Future<AppSettings> get() async => _parse(await _dio.get<Map<String, dynamic>>('/app-settings'));

  /// Chỉ gửi các trường đã đổi; `logoUrl: null` là gỡ logo.
  Future<AppSettings> update(Map<String, dynamic> body) async =>
      _parse(await _dio.patch<Map<String, dynamic>>('/admin/app-settings', data: body));

  /// Upload logo lên Cloudinary qua `POST /upload/image`, trả về URL https.
  Future<String> uploadLogo(XFile file) async {
    final formData = FormData.fromMap({'file': MultipartFile.fromBytes(await file.readAsBytes(), filename: file.name)});
    final response = await _dio.post<Map<String, dynamic>>('/upload/image', data: formData);
    final data = response.data?['data'];
    final url = data is Map ? (data['secure_url'] ?? data['url']) as String? : null;
    if (url == null || url.isEmpty) throw Exception('Không lấy được đường dẫn ảnh sau khi tải lên');
    return url;
  }

  AppSettings _parse(Response<Map<String, dynamic>> response) =>
      AppSettings.fromJson(response.data!['data'] as Map<String, dynamic>);
}

final appSettingsServiceProvider = Provider<AppSettingsService>((ref) {
  return AppSettingsService(dio: ref.watch(dioProvider));
});

const _savedKey = 'current';

/// Bản cài đặt lưu trên máy từ lần tải trước; `null` nếu chưa từng tải.
Future<AppSettings?> readSavedAppSettings(LocalStore store) async {
  final saved = await store.get(Boxes.appSettings, _savedKey);
  return saved == null ? null : AppSettings.fromJson(saved);
}

/// Ghi đè trong `main()` bằng [readSavedAppSettings] để khung hình đầu đã đúng màu admin chọn,
/// không nháy màu mặc định trong lúc chờ mạng.
final initialAppSettingsProvider = Provider<AppSettings>((ref) => AppSettings.defaults);

/// Tải từ máy chủ và lưu lại. Cài đặt chỉ là giao diện nên mọi lỗi đều lùi về bản lưu trên máy
/// (hoặc mặc định) thay vì chặn app.
final appSettingsProvider = FutureProvider<AppSettings>((ref) async {
  ref.refetchOnReconnect();
  final store = ref.watch(localStoreProvider);
  try {
    final settings = await ref.watch(appSettingsServiceProvider).get();
    await store.putAll(Boxes.appSettings, {_savedKey: settings.toJson()});
    return settings;
  } catch (e) {
    AppLogger.warning('Không tải được cài đặt ứng dụng, dùng bản lưu trên máy: $e', context: 'AppSettings');
    return await readSavedAppSettings(store) ?? ref.read(initialAppSettingsProvider);
  }
});

/// Cài đặt đang áp dụng: bản mới nhất từ máy chủ; trong lúc tải lần đầu thì bản lưu trên máy.
/// Khi tải lại (sau khi admin lưu) Riverpod vẫn giữ giá trị cũ nên theme không nháy.
final currentAppSettingsProvider = Provider<AppSettings>(
  (ref) => ref.watch(appSettingsProvider).value ?? ref.watch(initialAppSettingsProvider),
);

/// Byte logo lưu trong Hive (box `app_settings`, ngoài phần đăng xuất xóa) để màn đăng nhập
/// vẫn có logo khi offline. Tự tải lại khi admin đổi logo (URL đổi). Xem [loadSavedImage].
final savedLogoProvider = FutureProvider<Uint8List?>((ref) {
  final url = ref.watch(currentAppSettingsProvider.select((s) => s.logoUrl));
  return loadSavedImage(ref, box: Boxes.appSettings, key: 'logo', url: url);
});
