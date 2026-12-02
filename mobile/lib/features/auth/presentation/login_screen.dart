import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/widgets/coming_soon.dart';
import '../../../core/error/app_failure.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/saved_image.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../app_settings/data/app_settings_service.dart';
import '../../bank_listener/data/bank_listener_bridge.dart';
import '../../bank_listener/domain/bank_listener_setup.dart';
import '../../profile/data/profile_storage.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Logo và tên ứng dụng do admin cấu hình. Chưa có logo, hoặc tải ảnh lỗi (offline), thì hiện icon.
class _AppBrandHeader extends ConsumerWidget {
  const _AppBrandHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(currentAppSettingsProvider);
    final scheme = Theme.of(context).colorScheme;
    final fallback = Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(20)),
      child: Icon(Icons.groups_rounded, size: 40, color: scheme.onPrimaryContainer),
    );
    final logoUrl = settings.logoUrl;
    final savedLogo = ref.watch(savedLogoProvider).value;

    return Column(
      children: [
        if (logoUrl == null)
          fallback
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image(
              image: savedOrNetworkImage(savedLogo, logoUrl),
              width: 72,
              height: 72,
              fit: BoxFit.cover,
              semanticLabel: 'Logo ${settings.appName}',
              errorBuilder: (context, error, stackTrace) => fallback,
            ),
          ),
        const SizedBox(height: 12),
        Text(
          settings.appName,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: scheme.onSurface),
        ),
      ],
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _rememberMe = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Xóa cache hồ sơ và buộc tải lại từ máy chủ cho phiên đăng nhập mới —
  /// nếu không, `UserProfileNotifier` (khởi tạo từ lúc app mở, trước khi biết
  /// ai đăng nhập) vẫn giữ dữ liệu của tài khoản trước đó, kể cả cờ `isAdmin`.
  Future<void> _resetProfileForNewSession(WidgetRef ref, AuthResult result) async {
    await ref.read(profileStorageProvider).clear();
    // Kho cục bộ thuộc về một tài khoản; đăng nhập mới thì bỏ dữ liệu của phiên trước.
    await ref.read(localStoreProvider).clearAll();
    ref.read(groupSyncEngineProvider).resetSession();
    ref.invalidate(authStatusProvider);
    ref.invalidate(userProfileNotifierProvider);
    // Gửi tiếp khoản chi chưa đồng bộ của chính tài khoản này (spec G3-7, quyết định 6) — chờ hồ sơ MỚI
    // tải xong mới biết chủ hàng đợi. Lấy sender trước: màn đăng nhập đóng rồi thì `ref` không dùng được nữa.
    final sender = ref.read(outboxSenderProvider);
    ref.read(userProfileNotifierProvider.future).then((_) => sender.flush(), onError: (Object _) {}).ignore();
    // Máy đã bật tự ghi nhận thanh toán thì tự gắn tài khoản vừa đăng nhập (spec cổng lắng nghe Mục 12.2).
    // Lỗi (mất mạng…) không được chặn đăng nhập — vào màn cài đặt vẫn bấm "Gắn tài khoản này" được.
    if (ref.read(bankListenerBridgeProvider).isSupported) {
      ref.read(bankListenerSetupProvider).linkOnLogin(result.user['id'] as String).ignore();
    }
  }

  String _getErrorMessage(Object error) {
    if (error is ApiException) return error.message;
    // AuthService ném Exception('…') với câu tiếng Việt viết sẵn (vd. huỷ đăng nhập Google) — giữ câu đó.
    final str = error.toString();
    if (error is! DioException && str.startsWith('Exception: ')) return str.replaceFirst('Exception: ', '');
    return userMessage(error);
  }

  /// Quay lại trang người dùng định mở trước khi bị đẩy ra đăng nhập (VD: link mời nhóm).
  String _afterLoginLocation() {
    final from = GoRouterState.of(context).uri.queryParameters['from'];
    return from != null && from.startsWith('/') ? from : AppRoute.home;
  }

  Future<void> _handleGoogleSignIn(WidgetRef ref) async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      final authService = ref.read(authServiceProvider);
      final result = await authService.signInWithGoogle();

      if (!mounted) return;
      if (result != null) {
        await _resetProfileForNewSession(ref, result);
        if (mounted) context.go(_afterLoginLocation());
      } else {
        ScaffoldMessenger.of(context).showSnackBarNow(
          const SnackBar(content: Text('Đã hủy chọn tài khoản Google')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBarNow(
        SnackBar(
          content: Text(_getErrorMessage(e)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleEmailSignIn(WidgetRef ref) async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final result = await ref.read(authServiceProvider).signInWithDemo(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      if (!mounted) return;
      await _resetProfileForNewSession(ref, result);
      if (mounted) context.go(_afterLoginLocation());
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBarNow(
        SnackBar(
          content: Text(_getErrorMessage(e)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final primaryGreen = colorScheme.primary;
    final inputFillColor = colorScheme.surfaceContainerHighest;
    final borderColor = colorScheme.outlineVariant;

    return Scaffold(
      body: SafeArea(
        child: Consumer(
          builder: (context, ref, child) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 420),
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: borderColor, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: colorScheme.shadow.withValues(alpha: 0.04),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _AppBrandHeader(),
                        const SizedBox(height: 24),
                        // --- Field 1: Email / SĐT ---
                        Text(
                          'Số điện thoại hoặc Email',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Vui lòng nhập số điện thoại hoặc email';
                            }
                            return null;
                          },
                          decoration: InputDecoration(
                            hintText: 'Nhập số điện thoại hoặc email',
                            hintStyle: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 14,
                            ),
                            prefixIcon: Icon(
                              Icons.person_outline,
                              color: colorScheme.onSurfaceVariant,
                              size: 20,
                            ),
                            filled: true,
                            fillColor: inputFillColor,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(
                                color: primaryGreen,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // --- Field 2: Mật khẩu ---
                        Text(
                          'Mật khẩu',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Vui lòng nhập mật khẩu';
                            }
                            return null;
                          },
                          decoration: InputDecoration(
                            hintText: 'Nhập mật khẩu',
                            hintStyle: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 14,
                            ),
                            prefixIcon: Icon(
                              Icons.lock_outline,
                              color: colorScheme.onSurfaceVariant,
                              size: 20,
                            ),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: colorScheme.onSurfaceVariant,
                                size: 20,
                              ),
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                            ),
                            filled: true,
                            fillColor: inputFillColor,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(
                                color: primaryGreen,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // --- Options Row: Nhớ tài khoản & Quên mật khẩu ---
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: InkWell(
                                onTap: () {
                                  setState(() {
                                    _rememberMe = !_rememberMe;
                                  });
                                },
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: Checkbox(
                                        value: _rememberMe,
                                        activeColor: primaryGreen,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        side: BorderSide(
                                          color: colorScheme.onSurfaceVariant,
                                          width: 1.5,
                                        ),
                                        onChanged: (value) {
                                          setState(() {
                                            _rememberMe = value ?? false;
                                          });
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        'Nhớ tài khoản',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => showComingSoon(context),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                'Quên mật khẩu?',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: primaryGreen,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),

                        // --- Nút Đăng nhập ---
                        ElevatedButton(
                          onPressed: _isLoading ? null : () => _handleEmailSignIn(ref),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: BrandColors.of(context).fill,
                            foregroundColor: BrandColors.of(context).onFill,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                            ),
                          ),
                          child: _isLoading
                              ? SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    valueColor: AlwaysStoppedAnimation<Color>(BrandColors.of(context).onFill),
                                  ),
                                )
                              : const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      'Đăng nhập',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Icon(Icons.arrow_forward, size: 20),
                                  ],
                                ),
                        ),
                        const SizedBox(height: 28),

                        // --- Divider: hoặc tiếp tục với ---
                        Row(
                          children: [
                            Expanded(
                              child: Divider(
                                color: colorScheme.outlineVariant,
                                thickness: 1,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Text(
                                'hoặc tiếp tục với',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Divider(
                                color: colorScheme.outlineVariant,
                                thickness: 1,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),

                        // --- Social Login Buttons ---
                        Row(
                          children: [
                            // Google Button
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _isLoading ? null : () => _handleGoogleSignIn(ref),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  side: BorderSide(color: borderColor),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  backgroundColor: colorScheme.surface,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    _GoogleLogoIcon(),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Google',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),

                            // Apple Button
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _isLoading
                                    ? null
                                    : () => showComingSoon(context),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  side: BorderSide(color: borderColor),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  backgroundColor: colorScheme.surface,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.apple,
                                      color: colorScheme.onSurface,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Apple',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Custom Widget cho Logo Google 4 màu
class _GoogleLogoIcon extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 20,
      height: 20,
      child: CustomPaint(
        painter: _GoogleLogoPainter(),
      ),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double cx = w / 2;
    final double cy = h / 2;
    final double r = w / 2;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;

    // Red
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r - 1.75),
      -1.3,
      1.8,
      false,
      paint,
    );

    // Yellow
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r - 1.75),
      2.1,
      1.2,
      false,
      paint,
    );

    // Green
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r - 1.75),
      0.5,
      1.6,
      false,
      paint,
    );

    // Blue bar & arc
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r - 1.75),
      -0.5,
      1.0,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
