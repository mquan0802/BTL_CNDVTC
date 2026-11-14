import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../profile/domain/payout_account.dart';

class BankRule {
  const BankRule({
    required this.id,
    required this.code,
    required this.label,
    this.bankCode,
    required this.channel,
    required this.packageName,
    required this.creditAmountPattern,
    required this.debitAmountPattern,
    required this.sampleText,
    required this.debitSampleText,
    required this.enabled,
    required this.pendingFailures,
  });

  factory BankRule.fromJson(Map<String, dynamic> json) => BankRule(
        id: json['id'] as String,
        code: json['code'] as String,
        label: json['label'] as String,
        bankCode: json['bankCode'] as String?,
        channel: json['channel'] as String,
        packageName: json['packageName'] as String,
        creditAmountPattern: json['creditAmountPattern'] as String,
        debitAmountPattern: json['debitAmountPattern'] as String?,
        sampleText: json['sampleText'] as String,
        debitSampleText: json['debitSampleText'] as String?,
        enabled: json['enabled'] as bool,
        pendingFailures: json['pendingFailures'] as int? ?? 0,
      );

  final String id;
  final String code;
  final String label;

  /// Mã VietQR (vd. 'MB'). Null ở dòng tạo trước khi có cột này — ngân hàng đó chưa hiện ở bộ chọn tài khoản nhận tiền.
  final String? bankCode;
  final String channel;
  final String packageName;
  final String creditAmountPattern;
  final String? debitAmountPattern;
  final String sampleText;
  final String? debitSampleText;
  final bool enabled;

  /// Số sự kiện PARSE_FAILED chưa xử lý của package này — huy hiệu đỏ (spec Mục 10.2).
  final int pendingFailures;

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'label': label,
        'bankCode': bankCode,
        'channel': channel,
        'packageName': packageName,
        'creditAmountPattern': creditAmountPattern,
        'debitAmountPattern': debitAmountPattern,
        'sampleText': sampleText,
        'debitSampleText': debitSampleText,
        'enabled': enabled,
        'pendingFailures': pendingFailures,
      };
}

class DryRunResult {
  const DryRunResult({required this.creditAmount, required this.debitAmount, required this.refCode});

  factory DryRunResult.fromJson(Map<String, dynamic> json) => DryRunResult(
        creditAmount: json['creditAmount'] as String,
        debitAmount: json['debitAmount'] as String?,
        refCode: json['refCode'] as String,
      );

  final String creditAmount;
  final String? debitAmount;
  final String refCode;
}

class BankEventFailureItem {
  const BankEventFailureItem(
      {required this.id, required this.receivedAt, required this.refCode, required this.rawText});

  factory BankEventFailureItem.fromJson(Map<String, dynamic> json) => BankEventFailureItem(
        id: json['id'] as String,
        receivedAt: DateTime.parse(json['receivedAt'] as String),
        refCode: json['refCode'] as String,
        rawText: json['rawText'] as String?,
      );

  final String id;
  final DateTime receivedAt;
  final String refCode;
  final String? rawText;
}

class BankRulesAdminService {
  BankRulesAdminService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<List<BankRule>> listAll() async {
    final response = await _dio.get<Map<String, dynamic>>('/admin/bank-rules');
    return [for (final e in response.data!['data'] as List<dynamic>) BankRule.fromJson(e as Map<String, dynamic>)];
  }

  /// Đủ danh sách VietQR để gắn ngân hàng cho quy tắc (`/users/banks` chỉ còn ngân hàng đã cấu hình).
  Future<List<Bank>> vietQrBanks() async {
    final response = await _dio.get<Map<String, dynamic>>('/admin/bank-rules/vietqr-banks');
    return [for (final e in response.data!['data'] as List<dynamic>) Bank.fromJson(e as Map<String, dynamic>)];
  }

  Future<DryRunResult> dryRun(Map<String, dynamic> body) async {
    final response = await _dio.post<Map<String, dynamic>>('/admin/bank-rules/dry-run', data: body);
    return DryRunResult.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<BankRule> create(Map<String, dynamic> body) async {
    final response = await _dio.post<Map<String, dynamic>>('/admin/bank-rules', data: body);
    return BankRule.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  /// `code` không được gửi — server trả 400 nếu có (khoá sau khi tạo).
  Future<BankRule> update(String id, Map<String, dynamic> body) async {
    final response = await _dio.patch<Map<String, dynamic>>('/admin/bank-rules/$id', data: body);
    return BankRule.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<List<BankEventFailureItem>> failures(String id) async {
    final response = await _dio.get<Map<String, dynamic>>('/admin/bank-rules/$id/failures');
    return [
      for (final e in response.data!['data'] as List<dynamic>) BankEventFailureItem.fromJson(e as Map<String, dynamic>),
    ];
  }

  /// Chạy lại parse cho mọi sự kiện PARSE_FAILED của quy tắc này. Trả số sự kiện đã chạy lại.
  Future<int> reprocess(String id) async {
    final response = await _dio.post<Map<String, dynamic>>('/admin/bank-rules/$id/reprocess');
    return (response.data!['data'] as Map<String, dynamic>)['total'] as int;
  }
}

/// Lỗi kiểm quy tắc từ server (bốn bước kiểm, spec Mục 2.1.3) nằm ở `details.errors`; không có thì dùng message.
List<String> bankRuleErrors(Object e) {
  final inner = e is DioException ? e.error : e;
  if (inner is! ApiException) return [userMessage(e)];
  final details = inner.details;
  final list = details is Map ? details['errors'] : details;
  if (list is List && list.isNotEmpty) return [for (final item in list) '$item'];
  return [inner.message];
}

final bankRulesAdminServiceProvider = Provider<BankRulesAdminService>(
  (ref) => BankRulesAdminService(dio: ref.watch(dioProvider)),
);
