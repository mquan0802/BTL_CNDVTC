import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/cache/saved_image.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';

import '../../support/in_memory_local_store.dart';

final _image = FutureProvider.family<Uint8List?, String?>(
  (ref, url) => loadSavedImage(ref, box: Boxes.appSettings, key: 'logo', url: url),
);

void main() {
  late InMemoryLocalStore store;
  late List<String> downloaded;

  /// Mỗi lần gọi là một lần "mở app"; [online] false thì tải ảnh lỗi như mất mạng.
  Future<Uint8List?> load(String? url, {bool online = true}) async {
    final container = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(store),
      connectivityStateProvider.overrideWithValue(ConnectivityState.online),
      imageDownloaderProvider.overrideWithValue((u) async {
        if (!online) throw Exception('mất mạng');
        downloaded.add(u);
        return Uint8List.fromList(u.codeUnits);
      }),
    ]);
    addTearDown(container.dispose);
    return container.read(_image(url).future);
  }

  setUp(() {
    store = InMemoryLocalStore();
    downloaded = [];
  });

  test('có mạng thì tải và lưu; mở lại lúc mất mạng vẫn có ảnh, không tải lại', () async {
    expect(await load('https://a/logo1.png'), 'https://a/logo1.png'.codeUnits);

    expect(await load('https://a/logo1.png', online: false), 'https://a/logo1.png'.codeUnits);
    expect(downloaded, ['https://a/logo1.png']);
  });

  test('admin đổi logo (URL mới) thì tải ảnh mới, ghi đè ảnh cũ', () async {
    await load('https://a/logo1.png');

    expect(await load('https://a/logo2.png'), 'https://a/logo2.png'.codeUnits);
    expect(await load('https://a/logo2.png', online: false), 'https://a/logo2.png'.codeUnits);
  });

  test('URL mới mà tải lỗi: không trả ảnh cũ (để UI thử tải mạng), giữ bản cũ cho lần sau', () async {
    await load('https://a/logo1.png');

    expect(await load('https://a/logo2.png', online: false), isNull);
    expect(await load('https://a/logo1.png', online: false), isNotNull);
  });

  test('admin gỡ logo thì xóa bản lưu', () async {
    await load('https://a/logo1.png');

    expect(await load(null), isNull);
    expect(await store.get(Boxes.appSettings, 'logo'), isNull);
  });

  test('ảnh Cloudinary xin bản thu nhỏ, URL khác giữ nguyên', () {
    expect(
      thumbnailUrl('https://res.cloudinary.com/x/image/upload/v1/a.png'),
      'https://res.cloudinary.com/x/image/upload/w_256,h_256,c_limit/v1/a.png',
    );
    expect(thumbnailUrl('https://example.com/a.png'), 'https://example.com/a.png');
  });
}
