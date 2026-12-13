import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

/// Một yêu cầu xem hồ sơ uy tín từ tổ chức tín dụng và quyết định của người dùng (eKYC EK-03).
class ShareConsent {
  const ShareConsent({
    required this.id,
    required this.lenderName,
    required this.lenderCode,
    required this.scope,
    required this.purpose,
    required this.durationDays,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    required this.consentHash,
    required this.accessCount,
    required this.lastAccessedAt,
  });

  final String id;
  final String lenderName;
  final String lenderCode;

  /// `SCORE` hoặc `SCORE_AND_HISTORY_12M`.
  final String scope;
  final String purpose;
  final int durationDays;

  /// `PENDING`, `APPROVED` (đang hiệu lực), `DECLINED`, `REVOKED`, `EXPIRED`.
  final String status;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final String? consentHash;
  final int accessCount;
  final DateTime? lastAccessedAt;

  bool get isPending => status == 'PENDING';
  bool get isActive => status == 'APPROVED';

  factory ShareConsent.fromJson(Map<String, dynamic> json) {
    DateTime? date(String key) => json[key] == null ? null : DateTime.parse(json[key] as String).toLocal();
    return ShareConsent(
      id: json['id'] as String,
      lenderName: json['lenderName'] as String,
      lenderCode: json['lenderCode'] as String,
      scope: json['scope'] as String,
      purpose: json['purpose'] as String,
      durationDays: json['durationDays'] as int,
      status: json['status'] as String,
      createdAt: date('createdAt')!,
      expiresAt: date('expiresAt'),
      consentHash: json['consentHash'] as String?,
      accessCount: json['accessCount'] as int,
      lastAccessedAt: date('lastAccessedAt'),
    );
  }
}

String shareScopeLabel(String scope) => switch (scope) {
      'SCORE' => 'Chỉ số tóm tắt về việc trả nợ',
      'SCORE_AND_HISTORY_12M' => 'Chỉ số tóm tắt kèm lịch sử trả nợ 12 tháng',
      _ => scope,
    };

/// Gọi API `/credit-sharing/consents`.
class CreditSharingService {
  CreditSharingService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<List<ShareConsent>> list() async {
    final response = await _dio.get<Map<String, dynamic>>('/credit-sharing/consents');
    final data = response.data?['data'] as List<dynamic>? ?? const [];
    return data.map((item) => ShareConsent.fromJson(item as Map<String, dynamic>)).toList();
  }

  /// Ký đồng ý: [stepUpToken] lấy từ lần quét mặt `CONSENT_SIGN` gắn với đúng yêu cầu này.
  Future<ShareConsent> approve(String id, {required String stepUpToken}) =>
      _post('/credit-sharing/consents/$id/approve', headers: {'X-Step-Up-Token': stepUpToken});

  Future<ShareConsent> decline(String id) => _post('/credit-sharing/consents/$id/decline');

  Future<ShareConsent> revoke(String id) => _post('/credit-sharing/consents/$id/revoke');

  /// Quản trị: gửi yêu cầu thử từ "Công ty Tài chính Demo" tới người dùng có [userEmail] (thiết kế 5.5).
  Future<ShareConsent> sendDemoRequest(String userEmail) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/admin/credit-sharing/demo-requests',
      data: {'userEmail': userEmail},
    );
    return ShareConsent.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<ShareConsent> _post(String path, {Map<String, String>? headers}) async {
    final response = await _dio.post<Map<String, dynamic>>(path, options: Options(headers: headers));
    return ShareConsent.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
}

final creditSharingServiceProvider =
    Provider<CreditSharingService>((ref) => CreditSharingService(dio: ref.watch(dioProvider)));

final shareConsentsProvider = FutureProvider.autoDispose<List<ShareConsent>>(
  (ref) => ref.watch(creditSharingServiceProvider).list(),
);
