import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/app_retry.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/privacy/amount_visibility.dart';

import '../../support/in_memory_local_store.dart';

void main() {
  test('mặc định hiện số tiền; khi ẩn thì thay bằng ***', () async {
    expect(await readAmountsHidden(InMemoryLocalStore()), isFalse);
    expect(maskAmount('100k', hidden: false), '100k');
    expect(maskAmount('100k', hidden: true), '***');
  });

  test('bấm ẩn được lưu lại: mở lại app vẫn ẩn, bấm hiện thì lưu lại là hiện', () async {
    final store = InMemoryLocalStore();
    final container = ProviderContainer(overrides: [localStoreProvider.overrideWithValue(store)]);
    addTearDown(container.dispose);

    expect(container.read(amountsHiddenProvider), isFalse);
    await container.read(amountsHiddenProvider.notifier).toggle();
    expect(container.read(amountsHiddenProvider), isTrue);
    expect(await readAmountsHidden(store), isTrue);

    // Mở lại app: main() đọc kho rồi ghi đè giá trị ban đầu.
    final reopened = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(store),
      initialAmountsHiddenProvider.overrideWithValue(await readAmountsHidden(store)),
    ]);
    addTearDown(reopened.dispose);
    expect(reopened.read(amountsHiddenProvider), isTrue);

    await reopened.read(amountsHiddenProvider.notifier).toggle();
    expect(reopened.read(amountsHiddenProvider), isFalse);
    expect(await readAmountsHidden(store), isFalse);
  });

  test('đăng xuất (xóa dữ liệu tài khoản trên máy) không làm mất lựa chọn ẩn', () async {
    final store = InMemoryLocalStore();
    final container = ProviderContainer(overrides: [localStoreProvider.overrideWithValue(store)]);
    addTearDown(container.dispose);

    await container.read(amountsHiddenProvider.notifier).setHidden(true);
    await store.clearAll();

    expect(await readAmountsHidden(store), isTrue);
  });

  test('không ghi được vào máy thì màn hình vẫn đổi ngay', () async {
    // Không override localStoreProvider → đọc kho ném lỗi.
    final container = ProviderContainer(retry: noAutoRetry);
    addTearDown(container.dispose);

    await container.read(amountsHiddenProvider.notifier).toggle();

    expect(container.read(amountsHiddenProvider), isTrue);
  });
}
