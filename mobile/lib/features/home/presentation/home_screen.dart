import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/auth/token_storage.dart';
import '../../../core/config/app_config.dart';
import '../../../core/router/app_router.dart';

/// Màn hình Home tạm — dùng để test luồng auth + session persistence.
///
/// Hiển thị thông tin phiên đăng nhập (token đã lưu trong Secure Storage)
/// và nút Sign Out để kiểm tra xoá token + redirect về Login.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _isSigningOut = false;
  String? _accessTokenPreview;
  String? _refreshTokenPreview;

  @override
  void initState() {
    super.initState();
    _loadTokenPreviews();
  }

  Future<void> _loadTokenPreviews() async {
    final storage = SecureTokenStorage();
    final access = await storage.readAccessToken();
    final refresh = await storage.readRefreshToken();

    if (!mounted) return;
    setState(() {
      _accessTokenPreview = access != null && access.length > 20
          ? '${access.substring(0, 20)}...${access.substring(access.length - 10)}'
          : access;
      _refreshTokenPreview = refresh != null && refresh.length > 20
          ? '${refresh.substring(0, 20)}...${refresh.substring(refresh.length - 10)}'
          : refresh;
    });
  }

  Future<void> _handleSignOut() async {
    if (_isSigningOut) return;
    setState(() => _isSigningOut = true);

    try {
      final authService = ref.read(authServiceProvider);
      await authService.signOut();

      if (!mounted) return;
      context.go(AppRoute.login);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi đăng xuất: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSigningOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryGreen = Color(0xFF006839);

    return Scaffold(
      backgroundColor: const Color(0xFFF3F4F6),
      appBar: AppBar(
        title: const Text('Trang chủ'),
        backgroundColor: primaryGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _loadTokenPreviews,
            icon: const Icon(Icons.refresh),
            tooltip: 'Tải lại token',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Welcome Card ──
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF006839), Color(0xFF00A65A)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF006839).withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle_outline, color: Colors.white, size: 40),
                  SizedBox(height: 12),
                  Text(
                    'Đăng nhập thành công!',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Phiên đăng nhập đang được duy trì bằng Secure Storage.',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Token Info Card ──
            _buildInfoCard(
              title: 'Access Token',
              icon: Icons.vpn_key_outlined,
              value: _accessTokenPreview ?? 'Đang tải...',
              color: const Color(0xFF3B82F6),
            ),
            const SizedBox(height: 12),
            _buildInfoCard(
              title: 'Refresh Token',
              icon: Icons.lock_outline,
              value: _refreshTokenPreview ?? 'Đang tải...',
              color: const Color(0xFF8B5CF6),
            ),
            const SizedBox(height: 12),
            _buildInfoCard(
              title: 'API Base URL',
              icon: Icons.cloud_outlined,
              value: AppConfig.apiBaseUrl,
              color: const Color(0xFF06B6D4),
            ),
            const SizedBox(height: 32),

            // ── Test Instructions ──
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.lightbulb_outline, color: Color(0xFFD97706), size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Cách test Session Persistence',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF92400E),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    '1. Bạn đang ở đây → token đã lưu ✅\n'
                    '2. Tắt app hoàn toàn (remove from recents)\n'
                    '3. Mở lại app → nếu vào thẳng đây → session hoạt động ✅\n'
                    '4. Bấm "Đăng xuất" → về Login → token bị xoá ✅',
                    style: TextStyle(color: Color(0xFF78350F), fontSize: 13, height: 1.6),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ── Sign Out Button ──
            ElevatedButton.icon(
              onPressed: _isSigningOut ? null : _handleSignOut,
              icon: _isSigningOut
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.logout),
              label: Text(_isSigningOut ? 'Đang đăng xuất...' : 'Đăng xuất'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade600,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard({
    required String title,
    required IconData icon,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF1F2937),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
