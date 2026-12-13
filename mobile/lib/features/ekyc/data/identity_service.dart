import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';

/// Phiên bản văn bản đồng ý xử lý dữ liệu sinh trắc đang hiện ở màn giới thiệu.
/// Đổi nội dung văn bản thì tăng phiên bản: máy chủ lưu phiên bản người dùng đã đồng ý.
const biometricConsentVersion = '2026-12';

class IdentityStatus {
  const IdentityStatus({
    required this.isVerified,
    required this.legalName,
    required this.verifiedAt,
    required this.attemptsLeft,
    this.bankAccountName,
  });

  final bool isVerified;

  /// Họ tên theo CCCD, chỉ có khi đã xác minh.
  final String? legalName;

  /// Họ tên CCCD viết kiểu tên chủ tài khoản (`NGUYEN VAN AN`) — tên tài khoản nhận tiền phải trùng.
  final String? bankAccountName;
  final DateTime? verifiedAt;

  /// Số lần còn được thử trong 24 giờ.
  final int attemptsLeft;

  factory IdentityStatus.fromJson(Map<String, dynamic> json) => IdentityStatus(
        isVerified: json['kycStatus'] == 'VERIFIED',
        legalName: json['legalName'] as String?,
        bankAccountName: json['bankAccountName'] as String?,
        verifiedAt: json['verifiedAt'] == null ? null : DateTime.parse(json['verifiedAt'] as String).toLocal(),
        attemptsLeft: json['attemptsLeft'] as int,
      );
}

class VerificationResult {
  const VerificationResult({required this.status, required this.rejectReason});

  final IdentityStatus status;

  /// `null` khi đạt.
  final String? rejectReason;

  bool get passed => rejectReason == null;

  factory VerificationResult.fromJson(Map<String, dynamic> json) => VerificationResult(
        status: IdentityStatus.fromJson(json),
        rejectReason: json['rejectReason'] as String?,
      );
}

/// Mục đích quét mặt xác nhận (EK-02): đổi tài khoản nhận tiền.
const stepUpPurposePayoutChange = 'PAYOUT_CHANGE';

/// Mục đích quét mặt (EK-03): ký đồng ý chia sẻ hồ sơ; cần kèm id yêu cầu (`subjectId`).
const stepUpPurposeConsentSign = 'CONSENT_SIGN';

/// Kết quả `POST /identity/step-up`. Đạt thì có [token] để gửi kèm thao tác cần xác nhận.
class StepUpResult {
  const StepUpResult({required this.token, required this.rejectReason, required this.attemptsLeft});

  final String? token;
  final String? rejectReason;

  /// Số lần quét sai còn lại trong 24 giờ trước khi bị tạm khoá.
  final int attemptsLeft;

  bool get passed => token != null;

  factory StepUpResult.fromJson(Map<String, dynamic> json) => StepUpResult(
        token: json['stepUpToken'] as String?,
        rejectReason: json['rejectReason'] as String?,
        attemptsLeft: json['attemptsLeft'] as int,
      );
}

/// Mã lỗi ổn định của máy chủ (vd. `STEP_UP_REQUIRED`), `null` nếu không phải lỗi API.
String? apiErrorCode(Object error) =>
    error is DioException && error.error is ApiException ? (error.error! as ApiException).errorCode : null;

/// Lý do từ chối (mã ổn định từ máy chủ) → câu hướng dẫn cho người dùng.
String rejectReasonMessage(String code) => switch (code) {
      'DOCUMENT_INVALID' => 'Không đọc được CCCD. Chụp lại nơi đủ sáng, thẻ nằm trọn trong khung, không bị loá.',
      'DOCUMENT_EXPIRED' => 'CCCD đã hết hạn. Vui lòng dùng CCCD còn hạn.',
      'LIVENESS_FAILED' =>
        'Không xác nhận được người thật. Hãy chụp trực tiếp khuôn mặt, không dùng ảnh in hay màn hình.',
      'FACE_MISMATCH' => 'Khuôn mặt không khớp ảnh trên CCCD. Bỏ kính, khẩu trang, nhìn thẳng vào camera.',
      'UNDERAGE' => 'Cần đủ 18 tuổi để tạo hồ sơ uy tín.',
      'IDENTITY_ALREADY_LINKED' => 'CCCD này đã được xác minh cho một tài khoản khác.',
      _ => 'Xác minh chưa thành công ($code).',
    };

/// Gọi API eKYC (`/identity/...`). Máy chủ quyết định kết quả; app chỉ chụp và gửi ảnh.
class IdentityService {
  IdentityService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<IdentityStatus> getStatus() async {
    final response = await _dio.get<Map<String, dynamic>>('/identity/me');
    return IdentityStatus.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<VerificationResult> submit({
    required XFile cccdFront,
    required XFile cccdBack,
    required XFile selfie,
  }) async {
    Future<MultipartFile> part(XFile file) async => MultipartFile.fromBytes(
          await file.readAsBytes(),
          filename: 'photo.jpg', // ảnh webcam trên web không có tên; thiếu tên thì multer coi là ô chữ
          contentType: DioMediaType('image', 'jpeg'),
        );
    final formData = FormData.fromMap({
      'cccdFront': await part(cccdFront),
      'cccdBack': await part(cccdBack),
      'selfie': await part(selfie),
      'consentVersion': biometricConsentVersion,
    });
    final response = await _dio.post<Map<String, dynamic>>('/identity/verifications', data: formData);
    return VerificationResult.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  /// Quét mặt so với ảnh chân dung lưu lúc eKYC (EK-02).
  Future<StepUpResult> stepUp({required XFile selfie, required String purpose, String? subjectId}) async {
    final formData = FormData.fromMap({
      'selfie': MultipartFile.fromBytes(
        await selfie.readAsBytes(),
        filename: 'selfie.jpg',
        contentType: DioMediaType('image', 'jpeg'),
      ),
      'purpose': purpose,
      if (subjectId != null) 'subjectId': subjectId,
    });
    final response = await _dio.post<Map<String, dynamic>>('/identity/step-up', data: formData);
    return StepUpResult.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  Future<IdentityStatus> revoke() async {
    final response = await _dio.delete<Map<String, dynamic>>('/identity/me');
    return IdentityStatus.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
}

final identityServiceProvider = Provider<IdentityService>((ref) => IdentityService(dio: ref.watch(dioProvider)));

final identityStatusProvider = FutureProvider.autoDispose<IdentityStatus>(
  (ref) => ref.watch(identityServiceProvider).getStatus(),
);
