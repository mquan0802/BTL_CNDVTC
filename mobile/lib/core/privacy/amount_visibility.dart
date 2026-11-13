import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_logger.dart';
import '../offline/cache/offline_providers.dart';
import '../offline/storage/local_store.dart';

/// 18.1: chữ hiện thay cho số dư / tiền nợ khi người dùng bấm ẩn.
const hiddenAmountText = '***';

/// Trả về [text] khi đang hiện số tiền, [hiddenAmountText] khi đang ẩn.
String maskAmount(String text, {required bool hidden}) => hidden ? hiddenAmountText : text;

const _savedKey = 'amounts';

/// Lựa chọn ẩn số tiền đã lưu trên máy; chưa chọn bao giờ thì hiện.
Future<bool> readAmountsHidden(LocalStore store) async {
  final saved = await store.get(Boxes.uiPrefs, _savedKey);
  return saved?['hidden'] == true;
}

/// Ghi đè trong `main()` bằng [readAmountsHidden] để khung hình đầu tiên đã ẩn sẵn — không lộ số
/// tiền trong tích tắc chờ đọc kho.
final initialAmountsHiddenProvider = Provider<bool>((ref) => false);

/// `true` = đang ẩn số dư và tiền nợ. Một trạng thái chung cho cả app: ẩn ở màn nào thì mọi màn
/// cùng ẩn, và mở lại app vẫn giữ nguyên.
class AmountsHiddenNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(initialAmountsHiddenProvider);

  Future<void> toggle() => setHidden(!state);

  Future<void> setHidden(bool hidden) async {
    state = hidden;
    try {
      await ref.read(localStoreProvider).putAll(Boxes.uiPrefs, {
        _savedKey: {'hidden': hidden},
      });
    } catch (e) {
      // Không lưu được chỉ làm mất lựa chọn ở lần mở sau — màn hình vẫn đổi ngay.
      AppLogger.warning('Không lưu được lựa chọn ẩn số tiền: $e', context: 'AmountVisibility');
    }
  }
}

final amountsHiddenProvider = NotifierProvider<AmountsHiddenNotifier, bool>(AmountsHiddenNotifier.new);
