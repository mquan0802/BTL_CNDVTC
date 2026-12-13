import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/offline/cache/cached_fetch.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/storage/local_store.dart';
import '../domain/payout_account.dart';

/// Gọi API tài khoản nhận tiền (`/users/me/payout-account`) và danh sách
/// ngân hàng hỗ trợ VietQR (`/users/banks`).
class PayoutAccountService {
  PayoutAccountService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// `null` nếu người dùng chưa thiết lập tài khoản nhận tiền.
  Future<PayoutAccount?> getPayoutAccount() async {
    final response = await _dio.get<Map<String, dynamic>>('/users/me/payout-account');
    final data = response.data?['data'];
    return data is Map<String, dynamic> ? PayoutAccount.fromJson(data) : null;
  }

  Future<PayoutAccount> upsertPayoutAccount({
    required String bankCode,
    required String accountNumber,
    required String accountName,
    String? stepUpToken,
  }) async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/users/me/payout-account',
      data: {
        'bankCode': bankCode,
        'accountNumber': accountNumber,
        'accountName': accountName,
      },
      // Đổi sang số khác phải kèm token quét mặt (eKYC EK-02), thiếu thì máy chủ trả 403 STEP_UP_REQUIRED.
      options: stepUpToken == null ? null : Options(headers: {'X-Step-Up-Token': stepUpToken}),
    );
    return PayoutAccount.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<List<Bank>> getBanks() async {
    final response = await _dio.get<Map<String, dynamic>>('/users/banks');
    final data = response.data?['data'] as List<dynamic>? ?? const [];
    return data.map((item) => Bank.fromJson(item as Map<String, dynamic>)).toList();
  }
}

final payoutAccountServiceProvider = Provider<PayoutAccountService>((ref) {
  return PayoutAccountService(dio: ref.watch(dioProvider));
});

const _payoutAccountCacheKey = 'payout-account';

/// Tài khoản nhận tiền hiện tại: hiện ngay bản lưu trên máy, rồi hỏi máy chủ và ghi đè bản lưu —
/// nên đổi số tài khoản ở máy khác thì lần mở Hồ sơ kế tiếp (hoặc lúc có mạng lại) là đúng.
/// Máy chủ không trả lời được thì giữ bản lưu, `fromCache` = true để màn hình hiện icon chưa đồng bộ.
/// Box `apiCache` nằm trong `Boxes.cache` nên đăng nhập/đăng xuất là xóa.
final payoutAccountProvider = StreamProvider.autoDispose<Cached<PayoutAccount?>>((ref) async* {
  ref.refetchOnReconnect();
  final store = ref.watch(localStoreProvider);
  final service = ref.watch(payoutAccountServiceProvider);

  final saved = await store.get(Boxes.apiCache, _payoutAccountCacheKey);
  if (saved != null) {
    final json = saved['account'];
    yield Cached(
      json == null ? null : PayoutAccount.fromJson(json as Map<String, dynamic>),
      savedAt: DateTime.tryParse(saved['savedAt'] as String? ?? '') ?? DateTime(0),
    );
  }

  try {
    final account = await service.getPayoutAccount();
    await store.putAll(Boxes.apiCache, {
      _payoutAccountCacheKey: {'savedAt': DateTime.now().toIso8601String(), 'account': account?.toJson()},
    });
    yield Cached(account);
  } catch (_) {
    if (saved == null) rethrow; // chưa có gì để hiện thì báo lỗi; có bản lưu thì cứ hiện nó
  }
});

/// Có số tài khoản mới: xóa bản lưu trên máy rồi nạp lại từ máy chủ.
Future<void> reloadPayoutAccount(WidgetRef ref) async {
  await ref.read(localStoreProvider).deleteAll(Boxes.apiCache, [_payoutAccountCacheKey]);
  ref.invalidate(payoutAccountProvider);
}
