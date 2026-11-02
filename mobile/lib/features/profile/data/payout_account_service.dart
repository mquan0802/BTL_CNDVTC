import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/offline/cache/network_status.dart';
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
  }) async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/users/me/payout-account',
      data: {
        'bankCode': bankCode,
        'accountNumber': accountNumber,
        'accountName': accountName,
      },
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

/// Tài khoản nhận tiền hiện tại — không cache offline, dữ liệu hiếm đổi và
/// chỉ cần mới nhất khi người dùng mở dialog chỉnh sửa. Gọi
/// `ref.invalidate(payoutAccountProvider)` sau khi lưu để tile tự làm mới.
final payoutAccountProvider = FutureProvider.autoDispose<PayoutAccount?>((ref) {
  ref.refetchOnReconnect();
  return ref.watch(payoutAccountServiceProvider).getPayoutAccount();
});
