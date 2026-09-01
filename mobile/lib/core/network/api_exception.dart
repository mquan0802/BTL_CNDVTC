/// Ngoại lệ thống nhất cho mọi lỗi gọi API.
///
/// Backend luôn trả về lỗi theo cùng một cấu trúc (xem AllExceptionsFilter
/// phía NestJS). Lớp này chuyển cấu trúc đó thành một đối tượng Dart, nhờ vậy
/// tầng giao diện chỉ cần bắt duy nhất một loại ngoại lệ.
class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.errorCode,
    required this.message,
    this.details,
    this.requestId,
  });

  /// Mã HTTP. Bằng 0 khi lỗi xảy ra trước lúc nhận được phản hồi
  /// (mất mạng, hết thời gian chờ).
  final int statusCode;

  /// Mã lỗi ổn định do backend quy định, ví dụ 'EXPENSE_LOCKED'.
  /// Dùng mã này để phân nhánh xử lý, không dùng nội dung `message`.
  final String errorCode;

  /// Thông báo đã sẵn sàng hiển thị cho người dùng.
  final String message;

  /// Chi tiết bổ sung, thường là danh sách lỗi kiểm tra dữ liệu đầu vào.
  final Object? details;

  /// Mã truy vết, dùng để tra log phía máy chủ khi cần hỗ trợ người dùng.
  final String? requestId;

  /// Lỗi mạng: không kết nối được, hoặc hết thời gian chờ.
  bool get isNetworkError => statusCode == 0;

  /// Phiên đăng nhập không còn hợp lệ.
  bool get isUnauthorized => statusCode == 401;

  factory ApiException.fromJson(
    Map<String, dynamic> json, {
    required int statusCode,
  }) {
    return ApiException(
      statusCode: statusCode,
      errorCode: json['errorCode'] as String? ?? 'UNKNOWN_ERROR',
      message: json['message'] as String? ?? 'Đã có lỗi xảy ra',
      details: json['details'],
      requestId: json['requestId'] as String?,
    );
  }

  /// Lỗi không đến từ backend: mất mạng, hết thời gian chờ, huỷ request.
  factory ApiException.network(String message) => ApiException(
        statusCode: 0,
        errorCode: 'NETWORK_ERROR',
        message: message,
      );

  @override
  String toString() =>
      'ApiException($statusCode, $errorCode): $message'
      '${requestId != null ? ' [requestId: $requestId]' : ''}';
}
