import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../auth/token_storage.dart';
import '../logging/app_logger.dart';
import '../network/dio_client.dart';

/// Trạng thái xác thực hiện tại của ứng dụng.
enum AuthStatus { unknown, authenticated, unauthenticated }

/// Kết quả đăng nhập trả về từ backend.
class AuthResult {
  const AuthResult({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
  });

  factory AuthResult.fromJson(Map<String, dynamic> json) {
    return AuthResult(
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String,
      user: json['user'] as Map<String, dynamic>,
    );
  }

  final String accessToken;
  final String refreshToken;
  final Map<String, dynamic> user;
}

/// Quản lý toàn bộ luồng xác thực: Google Sign-In, demo login, refresh, sign-out.
///
/// Luồng Google Sign-In:
///   1. `google_sign_in` mở dialog chọn tài khoản Google
///   2. Lấy Google ID Token từ `GoogleSignInAuthentication`
///   3. (Tuỳ chọn) Đăng nhập Firebase Auth để dùng các dịch vụ Firebase khác
///   4. Gửi Google ID Token lên `POST /auth/google` → backend verify bằng
///      `google-auth-library` → cấp JWT riêng (access + refresh token)
///   5. Lưu JWT vào `TokenStorage`, `AuthInterceptor` tự gắn vào mọi request sau
/// Câu báo lỗi cho [PlatformException] của google_sign_in. Trên Android, plugin trả code `sign_in_failed` / `network_error`…
/// kèm message dạng `ApiException: <mã>: …` (GoogleSignInPlugin.java). Luôn giữ mã gốc để tra được nguyên nhân.
String googleSignInErrorMessage(PlatformException e) {
  final status = RegExp(r'ApiException: (\d+)').firstMatch(e.message ?? '')?.group(1);
  final detail = status != null ? '${e.code}, mã $status' : e.code;
  return switch (status ?? e.code) {
    // DEVELOPER_ERROR: SHA-1 chữ ký của bản cài chưa khai báo trong Firebase (thường do APK build trên máy khác).
    '10' => 'Bản app này chưa được đăng ký với Google ($detail). Cần thêm SHA-1 của máy build vào Firebase.',
    '7' || 'network_error' => 'Không kết nối được tới Google, kiểm tra mạng rồi thử lại ($detail).',
    _ => 'Đăng nhập Google thất bại ($detail).',
  };
}

class AuthService {
  static const String _serverClientId =
      '805779049689-cvvumtmaifarak2tnt15v4vnc4vuhv83.apps.googleusercontent.com';

  AuthService({
    required Dio dio,
    required TokenStorage tokenStorage,
    GoogleSignIn? googleSignIn,
    FirebaseAuth? firebaseAuth,
  })  : _dio = dio,
        _tokenStorage = tokenStorage,
        _googleSignIn = googleSignIn ??
            // Web cấm serverClientId (plugin assert), phải dùng clientId.
            GoogleSignIn(
              clientId: kIsWeb ? _serverClientId : null,
              serverClientId: kIsWeb ? null : _serverClientId,
            ),
        _customFirebaseAuth = firebaseAuth;

  final Dio _dio;
  final TokenStorage _tokenStorage;
  final GoogleSignIn _googleSignIn;
  final FirebaseAuth? _customFirebaseAuth;

  FirebaseAuth get _firebaseAuth => _customFirebaseAuth ?? FirebaseAuth.instance;

  // ─── Google Sign-In ──────────────────────────────────────────────────────

  /// Đăng nhập bằng Google. Trả về [AuthResult] từ backend hoặc `null` nếu
  /// người dùng huỷ dialog chọn tài khoản.
  Future<AuthResult?> signInWithGoogle() async {
    try {
      return await _signInWithGoogle();
    } on PlatformException catch (e) {
      // Lỗi của plugin Google xảy ra trước khi gọi backend — server không có log, nên phải hiện mã lỗi ra màn.
      AppLogger.error('Google Sign-In thất bại', context: 'AuthService', error: e);
      throw Exception(googleSignInErrorMessage(e));
    }
  }

  Future<AuthResult?> _signInWithGoogle() async {
    // Bước 1: Mở dialog Google Sign-In
    final googleUser = await _googleSignIn.signIn();
    if (googleUser == null) return null; // Người dùng huỷ

    // Bước 2: Lấy Google ID Token
    var googleAuth = await googleUser.authentication;
    var idToken = googleAuth.idToken;
    if (idToken == null) {
      // google_sign_in đôi khi trả về silent sign-in không kèm idToken mới
      // (tài khoản đã đăng nhập sẵn trên máy) dù người dùng vừa chọn thành
      // công. Đăng xuất rồi mở lại dialog một lần để ép cấp token mới,
      // thay vì báo lỗi cho một lượt đăng nhập thực ra đã thành công.
      await _googleSignIn.signOut();
      final retryUser = await _googleSignIn.signIn();
      if (retryUser == null) return null;
      googleAuth = await retryUser.authentication;
      idToken = googleAuth.idToken;
      if (idToken == null) {
        throw Exception('Không lấy được Google ID Token');
      }
    }

    // Bước 3 (tuỳ chọn): Đăng nhập Firebase Auth — cần cho FCM, analytics...
    try {
      final credential = GoogleAuthProvider.credential(
        idToken: idToken,
        accessToken: googleAuth.accessToken,
      );
      await _firebaseAuth.signInWithCredential(credential);
    } catch (e) {
      AppLogger.error(
        'Lỗi Firebase Auth credential (tiếp tục backend login)',
        context: 'AuthService',
        error: e,
      );
    }

    // Bước 4: Gửi Google ID Token lên backend
    return _authenticateWithBackend(idToken);
  }

  // ─── Demo Sign-In ────────────────────────────────────────────────────────

  /// Đăng nhập demo bằng email/mật khẩu (chỉ cho tài khoản seed).
  Future<AuthResult> signInWithDemo({
    required String email,
    required String password,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/demo',
      data: {'email': email, 'password': password},
    );

    final result = AuthResult.fromJson(_extractData(response));
    await _saveTokens(result);
    return result;
  }

  // ─── Sign-Out ────────────────────────────────────────────────────────────

  /// Đăng xuất: gọi backend thu hồi refresh token (QT-14), rồi mới xoá local.
  ///
  /// Thứ tự quan trọng: gọi API trước, xoá token sau. Gọi ngược thì server
  /// không thu hồi được vì không còn token để gửi kèm.
  Future<void> signOut() async {
    try {
      final refreshToken = await _tokenStorage.readRefreshToken();
      if (refreshToken != null && refreshToken.isNotEmpty) {
        // Mất mạng thì dio chờ hết connect/receive timeout (cả phút) — đăng xuất không được treo lâu thế.
        await _dio.post<dynamic>('/auth/sign-out', data: {'refreshToken': refreshToken}).timeout(const Duration(seconds: 5));
      }
    } catch (e) {
      // Lỗi mạng khi sign-out không nên chặn việc xoá token local.
      // Token hết hạn tự nhiên sau 7 ngày.
      AppLogger.error('Lỗi khi gọi sign-out API', context: 'AuthService', error: e);
    } finally {
      await _googleSignIn.signOut();
      await _firebaseAuth.signOut();
      await _tokenStorage.clear();
    }
  }

  /// Đăng xuất mọi thiết bị.
  Future<void> signOutAll() async {
    try {
      await _dio.post('/auth/sign-out-all');
    } catch (e) {
      AppLogger.error('Lỗi khi gọi sign-out-all API', context: 'AuthService', error: e);
    } finally {
      await _googleSignIn.signOut();
      await _firebaseAuth.signOut();
      await _tokenStorage.clear();
    }
  }

  // ─── Session Check ───────────────────────────────────────────────────────

  /// Kiểm tra có phiên đăng nhập hợp lệ hay không.
  /// Dùng khi khởi động app để quyết định vào màn hình chính hay đăng nhập.
  Future<AuthStatus> checkSession() async {
    final accessToken = await _tokenStorage.readAccessToken();
    if (accessToken == null || accessToken.isEmpty) {
      return AuthStatus.unauthenticated;
    }
    // Token có thể hết hạn nhưng AuthInterceptor sẽ tự refresh.
    // Nếu cả refresh token cũng hết thì interceptor xoá token và trả 401.
    return AuthStatus.authenticated;
  }

  // ─── Helpers ─────────────────────────────────────────────────────────────

  Future<AuthResult> _authenticateWithBackend(String idToken) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/google',
      data: {'idToken': idToken},
    );

    final result = AuthResult.fromJson(_extractData(response));
    await _saveTokens(result);
    return result;
  }

  Future<void> _saveTokens(AuthResult result) async {
    await _tokenStorage.save(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
    );
  }

  /// Trích data từ response — hỗ trợ cả format `{ data: {...} }` và flat.
  Map<String, dynamic> _extractData(Response<Map<String, dynamic>> response) {
    final payload = response.data ?? const <String, dynamic>{};
    if (payload['data'] is Map<String, dynamic>) {
      return payload['data'] as Map<String, dynamic>;
    }
    return payload;
  }
}

// ─── Riverpod Providers ──────────────────────────────────────────────────────

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return SecureTokenStorage();
});

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(
    dio: ref.watch(dioProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
  );
});

final authStatusProvider = FutureProvider<AuthStatus>((ref) {
  return ref.watch(authServiceProvider).checkSession();
});
