import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/router/app_router.dart';
import '../domain/user_profile.dart';
import 'user_profile_notifier.dart';

/// Màn hình Hồ sơ cá nhân (Profile) — Hiển thị và quản lý thông tin người dùng,
/// tùy chọn giao diện, thông báo và hỗ trợ.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(userProfileNotifierProvider);
    const primaryGreen = Color(0xFF006839);
    const backgroundColor = Color(0xFFF3F4F6);

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'Hồ sơ cá nhân',
          style: TextStyle(
            color: Color(0xFF1F2937),
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: false,
      ),
      body: profileAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: primaryGreen),
        ),
        error: (err, stack) => Center(
          child: Text('Lỗi tải thông tin: $err'),
        ),
        data: (profile) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ─── Header: Thẻ người dùng ───
                _buildUserHeaderCard(context, ref, profile),

                const SizedBox(height: 24),

                // ─── Thẻ 1: Bảo mật & Tiền tệ ───
                _buildCardGroup([
                  _buildListTile(
                    icon: Icons.lock_outline_rounded,
                    iconBgColor: const Color(0xFFEFF6FF),
                    iconColor: const Color(0xFF2563EB),
                    title: 'Đổi mật khẩu',
                    subtitle: 'Cập nhật mật khẩu bảo mật tài khoản',
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Tính năng đổi mật khẩu đang phát triển'),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1, indent: 64, color: Color(0xFFF3F4F6)),
                  _buildListTile(
                    icon: Icons.account_balance_wallet_outlined,
                    iconBgColor: const Color(0xFFEFF6FF),
                    iconColor: const Color(0xFF2563EB),
                    title: 'Tiền tệ mặc định',
                    subtitle: 'Đơn vị VNĐ (Đồng)',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD1FAE5),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            profile.currency,
                            style: const TextStyle(
                              color: Color(0xFF059669),
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right, color: Colors.grey),
                      ],
                    ),
                    onTap: () {},
                  ),
                ]),

                const SizedBox(height: 24),

                // ─── Thẻ 2: Tùy chọn ───
                const Text(
                  'Tùy chọn',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 12),
                _buildCardGroup([
                  _buildListTile(
                    icon: Icons.dark_mode_outlined,
                    iconBgColor: const Color(0xFFEFF6FF),
                    iconColor: const Color(0xFF2563EB),
                    title: 'Chế độ tối/sáng',
                    subtitle: profile.darkMode
                        ? 'Giao diện tối đang bật'
                        : 'Giao diện sáng mặc định',
                    trailing: Switch(
                      value: profile.darkMode,
                      activeTrackColor: primaryGreen,
                      onChanged: (val) {
                        ref
                            .read(userProfileNotifierProvider.notifier)
                            .toggleDarkMode(val);
                      },
                    ),
                  ),
                  const Divider(height: 1, indent: 64, color: Color(0xFFF3F4F6)),
                  _buildListTile(
                    icon: Icons.notifications_none_rounded,
                    iconBgColor: const Color(0xFFEFF6FF),
                    iconColor: const Color(0xFF2563EB),
                    title: 'Thông báo',
                    subtitle: 'Nhận thông báo khi có chi phí mới',
                    trailing: Switch(
                      value: profile.notificationsEnabled,
                      activeTrackColor: primaryGreen,
                      onChanged: (val) {
                        ref
                            .read(userProfileNotifierProvider.notifier)
                            .toggleNotifications(val);
                      },
                    ),
                  ),
                  const Divider(height: 1, indent: 64, color: Color(0xFFF3F4F6)),
                  _buildListTile(
                    icon: Icons.language_rounded,
                    iconBgColor: const Color(0xFFEFF6FF),
                    iconColor: const Color(0xFF2563EB),
                    title: 'Ngôn ngữ',
                    subtitle: profile.language,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          profile.language,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right, color: Colors.grey),
                      ],
                    ),
                    onTap: () {},
                  ),
                ]),

                const SizedBox(height: 24),

                // ─── Thẻ 3: Hỗ trợ & Pháp lý ───
                const Text(
                  'Hỗ trợ & Pháp lý',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 12),
                _buildCardGroup([
                  _buildListTile(
                    icon: Icons.help_outline_rounded,
                    iconBgColor: const Color(0xFFEFF6FF),
                    iconColor: const Color(0xFF2563EB),
                    title: 'Trợ giúp',
                    subtitle: 'FAQs và liên hệ hỗ trợ khách hàng',
                    onTap: () {},
                  ),
                  const Divider(height: 1, indent: 64, color: Color(0xFFF3F4F6)),
                  _buildListTile(
                    icon: Icons.description_outlined,
                    iconBgColor: const Color(0xFFEFF6FF),
                    iconColor: const Color(0xFF2563EB),
                    title: 'Điều khoản',
                    subtitle: 'Chính sách bảo mật và điều khoản dịch vụ',
                    onTap: () {},
                  ),
                  const Divider(height: 1, indent: 64, color: Color(0xFFF3F4F6)),
                  _buildListTile(
                    icon: Icons.logout_rounded,
                    iconBgColor: const Color(0xFFFEE2E2),
                    iconColor: const Color(0xFFDC2626),
                    title: 'Đăng xuất',
                    titleColor: const Color(0xFFDC2626),
                    subtitle: 'Thoát khỏi phiên đăng nhập hiện tại',
                    subtitleColor: const Color(0xFFEF4444),
                    trailingIconColor: const Color(0xFFDC2626),
                    onTap: () => _showLogoutDialog(context, ref),
                  ),
                ]),

                const SizedBox(height: 32),
              ],
            ),
          );
        },
      ),
    );
  }

  // ─── Helper Widgets ───

  Widget _buildUserHeaderCard(
    BuildContext context,
    WidgetRef ref,
    UserProfile profile,
  ) {
    const primaryGreen = Color(0xFF006839);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Avatar với viền lá cây mềm mại
          Stack(
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: primaryGreen.withValues(alpha: 0.1),
                backgroundImage: profile.avatarUrl != null &&
                        profile.avatarUrl!.isNotEmpty
                    ? NetworkImage(profile.avatarUrl!)
                    : null,
                child: profile.avatarUrl == null || profile.avatarUrl!.isEmpty
                    ? Text(
                        profile.name.isNotEmpty
                            ? profile.name[0].toUpperCase()
                            : 'U',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: primaryGreen,
                        ),
                      )
                    : null,
              ),
            ],
          ),
          const SizedBox(width: 16),
          // Thông tin người dùng
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F2937),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  profile.phone != null && profile.phone!.isNotEmpty
                      ? '${profile.email} • ${profile.phone}'
                      : profile.email,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () => _showEditProfileDialog(context, ref, profile),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: primaryGreen.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.edit_outlined, size: 14, color: primaryGreen),
                        SizedBox(width: 4),
                        Text(
                          'Chỉnh sửa hồ sơ',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: primaryGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardGroup(List<Widget> children) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE5E7EB)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(children: children),
      ),
    );
  }

  Widget _buildListTile({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String title,
    required String subtitle,
    Color? titleColor,
    Color? subtitleColor,
    Color? trailingIconColor,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: iconBgColor,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: iconColor, size: 22),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: titleColor ?? const Color(0xFF1F2937),
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: 13,
          color: subtitleColor ?? Colors.grey.shade500,
        ),
      ),
      trailing: trailing ??
          Icon(
            Icons.chevron_right,
            color: trailingIconColor ?? Colors.grey.shade400,
          ),
      onTap: onTap,
    );
  }

  // ─── Dialog chỉnh sửa hồ sơ & Upload ảnh Cloudinary ───

  void _showEditProfileDialog(
    BuildContext context,
    WidgetRef ref,
    UserProfile currentProfile,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) => _EditProfileDialog(
        currentProfile: currentProfile,
        ref: ref,
      ),
    );
  }

  // ─── Dialog xác nhận đăng xuất ───

  void _showLogoutDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: Color(0xFFDC2626)),
            SizedBox(width: 8),
            Text('Xác nhận đăng xuất'),
          ],
        ),
        content: const Text(
          'Bạn có chắc chắn muốn thoát khỏi phiên đăng nhập hiện tại không?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Hủy', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              await ref.read(authServiceProvider).signOut();
              if (context.mounted) {
                context.go(AppRoute.login);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
  }
}

/// Dialog chỉnh sửa thông tin hồ sơ kèm Upload ảnh đại diện lên Cloudinary.
class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog({
    required this.currentProfile,
    required this.ref,
  });

  final UserProfile currentProfile;
  final WidgetRef ref;

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  late TextEditingController _nameController;
  late TextEditingController _phoneController;

  String? _uploadedAvatarUrl;
  bool _isUploadingImage = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentProfile.name);
    _phoneController = TextEditingController(text: widget.currentProfile.phone ?? '');
    _uploadedAvatarUrl = widget.currentProfile.avatarUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  /// Chọn ảnh từ thiết bị và upload ngay lên Cloudinary qua API POST /upload/image
  Future<void> _pickAndUploadImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );

    if (pickedFile == null) return;

    setState(() => _isUploadingImage = true);

    try {
      final dio = widget.ref.read(dioProvider);
      final fileData = await MultipartFile.fromFile(
        pickedFile.path,
        filename: pickedFile.name,
      );

      final formData = FormData.fromMap({'file': fileData});
      final response = await dio.post<Map<String, dynamic>>(
        '/upload/image',
        data: formData,
      );

      final payload = response.data ?? {};
      final data = payload['data'] is Map<String, dynamic>
          ? payload['data'] as Map<String, dynamic>
          : payload;

      final imageUrl = data['secure_url'] as String? ?? data['url'] as String?;

      if (imageUrl != null && imageUrl.isNotEmpty) {
        setState(() {
          _uploadedAvatarUrl = imageUrl;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Tải ảnh lên thành công! Bấm "Lưu" để cập nhật hồ sơ.'),
              backgroundColor: Color(0xFF006839),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lỗi tải ảnh lên Cloudinary: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingImage = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryGreen = Color(0xFF006839);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text(
        'Chỉnh sửa hồ sơ',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Avatar picker với icon camera
            GestureDetector(
              onTap: _isUploadingImage ? null : _pickAndUploadImage,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircleAvatar(
                    radius: 44,
                    backgroundColor: primaryGreen.withValues(alpha: 0.1),
                    backgroundImage: _uploadedAvatarUrl != null &&
                            _uploadedAvatarUrl!.isNotEmpty
                        ? NetworkImage(_uploadedAvatarUrl!)
                        : null,
                    child: _uploadedAvatarUrl == null ||
                            _uploadedAvatarUrl!.isEmpty
                        ? const Icon(Icons.person, size: 48, color: primaryGreen)
                        : null,
                  ),
                  if (_isUploadingImage)
                    Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.4),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 3,
                        ),
                      ),
                    )
                  else
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: primaryGreen,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Chạm vào ảnh để thay đổi',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
            ),
            const SizedBox(height: 20),

            // Field: Họ tên
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'Họ và tên',
                prefixIcon: const Icon(Icons.person_outline),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Field: SĐT
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Số điện thoại',
                prefixIcon: const Icon(Icons.phone_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          onPressed: () {
            widget.ref
                .read(userProfileNotifierProvider.notifier)
                .updateProfile(
                  name: _nameController.text.trim(),
                  phone: _phoneController.text.trim(),
                  avatarUrl: _uploadedAvatarUrl,
                );
            Navigator.pop(context);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryGreen,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}
