import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/router/app_router.dart';
import '../../friends/data/friends_service.dart';
import '../../share_channels/presentation/share_link_bottom_sheet.dart';
import '../data/profile_storage.dart';
import '../domain/user_profile.dart';
import 'user_profile_notifier.dart';

/// Deep link kết bạn của một tài khoản — tĩnh, dùng lại được, không hết hạn
/// (xem `FriendshipsService.getFriendLinkPreview` ở backend).
String _friendDeepLink(String userId) => 'group_expense://friend/$userId';

/// Chuỗi hiển thị rút gọn cho đẹp mắt, khác với deep link thật dùng để copy/share.
String _friendLinkDisplay(String userId) {
  final shortId = userId.length >= 8 ? userId.substring(0, 8) : userId;
  return 'group_expense.app/u/$shortId';
}

/// Màn hình Hồ sơ cá nhân (Profile) — Hiển thị và quản lý thông tin người dùng,
/// tùy chọn giao diện tối/sáng, thông báo và hỗ trợ.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(userProfileNotifierProvider);
    final primaryGreen = Theme.of(context).colorScheme.primary;

    return profileAsync.when(
      loading: () => Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: primaryGreen),
        ),
      ),
      error: (err, stack) => Scaffold(
        body: Center(
          child: Text('Lỗi tải thông tin: $err'),
        ),
      ),
      data: (profile) {
        // Chỉ đọc màu từ ColorScheme của Theme — không tự tính lại theo
        // profile.darkMode nữa. Theme (main.dart) đã là nguồn duy nhất
        // quyết định sáng/tối; tính lại ở đây từng khiến những chỗ quên
        // nhánh isDark (icon mặc định, dialog sửa hồ sơ...) bị bỏ sót.
        final colorScheme = Theme.of(context).colorScheme;
        final cardBg = colorScheme.surfaceContainerHighest;
        final titleColor = colorScheme.onSurface;
        final subtitleColor = colorScheme.onSurfaceVariant;
        final borderColor = colorScheme.outlineVariant;
        final dividerColor = colorScheme.outlineVariant;
        final tileIconBg = colorScheme.secondaryContainer;
        final tileIconColor = colorScheme.onSecondaryContainer;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              'Hồ sơ cá nhân',
              style: TextStyle(
                color: titleColor,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            centerTitle: false,
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ─── Header: Card chia sẻ hồ sơ (kiểu Locket) ───
                _buildShareProfileCard(
                  context,
                  ref,
                  profile,
                  cardBg: cardBg,
                  titleColor: titleColor,
                  subtitleColor: subtitleColor,
                  borderColor: borderColor,
                ),

                const SizedBox(height: 24),

                // ─── Thẻ 1: Bảo mật & Tiền tệ ───
                _buildCardGroup(
                  cardBg: cardBg,
                  borderColor: borderColor,
                  children: [
                    _buildListTile(
                      icon: Icons.lock_outline_rounded,
                      iconBgColor: tileIconBg,
                      iconColor: tileIconColor,
                      title: 'Đổi mật khẩu',
                      subtitle: 'Cập nhật mật khẩu bảo mật tài khoản',
                      titleColor: titleColor,
                      subtitleColor: subtitleColor,
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Tính năng đổi mật khẩu đang phát triển'),
                          ),
                        );
                      },
                    ),
                    Divider(height: 1, indent: 64, color: dividerColor),
                    _buildListTile(
                      icon: Icons.account_balance_wallet_outlined,
                      iconBgColor: tileIconBg,
                      iconColor: tileIconColor,
                      title: 'Tiền tệ mặc định',
                      subtitle: 'Đơn vị VNĐ (Đồng)',
                      titleColor: titleColor,
                      subtitleColor: subtitleColor,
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
                          Icon(Icons.chevron_right, color: subtitleColor),
                        ],
                      ),
                      onTap: () {},
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                if (profile.isAdmin) ...[
                  _buildCardGroup(
                    cardBg: cardBg,
                    borderColor: borderColor,
                    children: [
                      _buildListTile(
                        icon: Icons.admin_panel_settings_outlined,
                        iconBgColor: tileIconBg,
                        iconColor: tileIconColor,
                        title: 'Quản trị',
                        subtitle: 'Cấu hình kênh chia sẻ và hệ thống',
                        titleColor: titleColor,
                        subtitleColor: subtitleColor,
                        onTap: () => context.push(AppRoute.admin),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],

                // ─── Thẻ 2: Tùy chọn ───
                Text(
                  'Tùy chọn',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 12),
                _buildCardGroup(
                  cardBg: cardBg,
                  borderColor: borderColor,
                  children: [
                    _buildListTile(
                      icon: Icons.dark_mode_outlined,
                      iconBgColor: tileIconBg,
                      iconColor: tileIconColor,
                      title: 'Chế độ tối/sáng',
                      subtitle: profile.darkMode
                          ? 'Giao diện tối đang bật'
                          : 'Giao diện sáng mặc định',
                      titleColor: titleColor,
                      subtitleColor: subtitleColor,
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
                    Divider(height: 1, indent: 64, color: dividerColor),
                    _buildListTile(
                      icon: Icons.notifications_none_rounded,
                      iconBgColor: tileIconBg,
                      iconColor: tileIconColor,
                      title: 'Thông báo',
                      subtitle: 'Nhận thông báo khi có chi phí mới',
                      titleColor: titleColor,
                      subtitleColor: subtitleColor,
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
                    Divider(height: 1, indent: 64, color: dividerColor),
                    _buildListTile(
                      icon: Icons.language_rounded,
                      iconBgColor: tileIconBg,
                      iconColor: tileIconColor,
                      title: 'Ngôn ngữ',
                      subtitle: profile.language,
                      titleColor: titleColor,
                      subtitleColor: subtitleColor,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            profile.language,
                            style: TextStyle(
                              color: subtitleColor,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(Icons.chevron_right, color: subtitleColor),
                        ],
                      ),
                      onTap: () {},
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // ─── Thẻ 3: Hỗ trợ & Pháp lý ───
                Text(
                  'Hỗ trợ & Pháp lý',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 12),
                _buildCardGroup(
                  cardBg: cardBg,
                  borderColor: borderColor,
                  children: [
                    _buildListTile(
                      icon: Icons.help_outline_rounded,
                      iconBgColor: tileIconBg,
                      iconColor: tileIconColor,
                      title: 'Trợ giúp',
                      subtitle: 'FAQs và liên hệ hỗ trợ khách hàng',
                      titleColor: titleColor,
                      subtitleColor: subtitleColor,
                      onTap: () {},
                    ),
                    Divider(height: 1, indent: 64, color: dividerColor),
                    _buildListTile(
                      icon: Icons.description_outlined,
                      iconBgColor: tileIconBg,
                      iconColor: tileIconColor,
                      title: 'Điều khoản',
                      subtitle: 'Chính sách bảo mật và điều khoản dịch vụ',
                      titleColor: titleColor,
                      subtitleColor: subtitleColor,
                      onTap: () {},
                    ),
                    Divider(height: 1, indent: 64, color: dividerColor),
                    _buildListTile(
                      icon: Icons.logout_rounded,
                      iconBgColor: colorScheme.errorContainer,
                      iconColor: colorScheme.error,
                      title: 'Đăng xuất',
                      titleColor: colorScheme.error,
                      subtitle: 'Thoát khỏi phiên đăng nhập hiện tại',
                      subtitleColor: colorScheme.error,
                      trailingIconColor: colorScheme.error,
                      onTap: () => _showLogoutDialog(context, ref),
                    ),
                  ],
                ),

                const SizedBox(height: 32),
              ],
            ),
          ),
        );
      },
    );
  }

  // ─── Helper Widgets ───

  Widget _buildShareProfileCard(
    BuildContext context,
    WidgetRef ref,
    UserProfile profile, {
    required Color cardBg,
    required Color titleColor,
    required Color subtitleColor,
    required Color borderColor,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final primaryGreen = colorScheme.primary;
    final deepLink = _friendDeepLink(profile.id);
    final linkDisplay = _friendLinkDisplay(profile.id);
    final friendsCountAsync = ref.watch(friendsCountProvider);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Avatar tròn có viền màu, badge bút chì để mở dialog chỉnh sửa.
          GestureDetector(
            onTap: () => _showEditProfileDialog(context, ref, profile),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: primaryGreen, width: 3),
                  ),
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: primaryGreen.withValues(alpha: 0.1),
                    backgroundImage: profile.avatarUrl != null && profile.avatarUrl!.isNotEmpty
                        ? NetworkImage(profile.avatarUrl!)
                        : null,
                    child: profile.avatarUrl == null || profile.avatarUrl!.isEmpty
                        ? Text(
                            profile.name.isNotEmpty ? profile.name[0].toUpperCase() : 'U',
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                              color: primaryGreen,
                            ),
                          )
                        : null,
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: primaryGreen,
                      shape: BoxShape.circle,
                      border: Border.all(color: cardBg, width: 2),
                    ),
                    child: const Icon(Icons.edit, size: 14, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            profile.name,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: titleColor,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.link_rounded, size: 14, color: subtitleColor),
              const SizedBox(width: 4),
              Text(
                linkDisplay,
                style: TextStyle(fontSize: 13, color: subtitleColor),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildRoundActionButton(
                icon: Icons.people_alt_rounded,
                label: switch (friendsCountAsync) {
                  AsyncData(:final value) => '$value người bạn',
                  AsyncError() => '— người bạn',
                  _ => '… người bạn',
                },
                iconBg: colorScheme.secondaryContainer,
                iconColor: colorScheme.onSecondaryContainer,
                textColor: subtitleColor,
                onTap: null,
              ),
              _buildRoundActionButton(
                icon: Icons.copy_rounded,
                label: 'Sao chép liên kết',
                iconBg: colorScheme.secondaryContainer,
                iconColor: colorScheme.onSecondaryContainer,
                textColor: subtitleColor,
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: deepLink));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Đã sao chép liên kết kết bạn')),
                    );
                  }
                },
              ),
              _buildRoundActionButton(
                icon: Icons.ios_share_rounded,
                label: 'Chia sẻ liên kết',
                iconBg: colorScheme.secondaryContainer,
                iconColor: colorScheme.onSecondaryContainer,
                textColor: subtitleColor,
                onTap: () => showShareLinkBottomSheet(context, link: deepLink),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRoundActionButton({
    required IconData icon,
    required String label,
    required Color iconBg,
    required Color iconColor,
    required Color textColor,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 76,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: textColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardGroup({
    required List<Widget> children,
    required Color cardBg,
    required Color borderColor,
  }) {
    return Builder(
      builder: (context) {
        final colorScheme = Theme.of(context).colorScheme;
        return Material(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderColor),
              boxShadow: [
                BoxShadow(
                  color: colorScheme.shadow.withValues(alpha: 0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(children: children),
          ),
        );
      },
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
    return Builder(
      builder: (context) {
        final colorScheme = Theme.of(context).colorScheme;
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
              color: titleColor ?? colorScheme.onSurface,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: TextStyle(
              fontSize: 13,
              color: subtitleColor ?? colorScheme.onSurfaceVariant,
            ),
          ),
          trailing: trailing ??
              Icon(
                Icons.chevron_right,
                color: trailingIconColor ?? colorScheme.onSurfaceVariant,
              ),
          onTap: onTap,
        );
      },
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
    final colorScheme = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.logout_rounded, color: colorScheme.error),
            const SizedBox(width: 8),
            const Text('Xác nhận đăng xuất'),
          ],
        ),
        content: const Text(
          'Bạn có chắc chắn muốn thoát khỏi phiên đăng nhập hiện tại không?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text('Hủy', style: TextStyle(color: colorScheme.onSurfaceVariant)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              await ref.read(authServiceProvider).signOut();
              await ref.read(profileStorageProvider).clear();
              await ref.read(localStoreProvider).clearAll();
              ref.invalidate(authStatusProvider);
              ref.invalidate(userProfileNotifierProvider);
              if (context.mounted) {
                context.go(AppRoute.login);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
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

  String? _uploadedAvatarUrl;
  bool _isUploadingImage = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentProfile.name);
    _uploadedAvatarUrl = widget.currentProfile.avatarUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    setState(() => _isSaving = true);
    try {
      await widget.ref.read(userProfileNotifierProvider.notifier).updateProfile(
            name: _nameController.text.trim(),
            avatarUrl: _uploadedAvatarUrl,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lỗi cập nhật hồ sơ: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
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
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingImage = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final primaryGreen = colorScheme.primary;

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
                        ? Icon(Icons.person, size: 48, color: primaryGreen)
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
                          border: Border.all(color: colorScheme.surface, width: 2),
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
              _isUploadingImage
                  ? 'Đang tải ảnh lên Cloudinary...'
                  : 'Chạm vào ảnh để thay đổi',
              style: TextStyle(
                fontSize: 12,
                color: _isUploadingImage ? primaryGreen : colorScheme.onSurfaceVariant,
                fontWeight: _isUploadingImage ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            const SizedBox(height: 20),

            // Field: Họ tên
            TextField(
              controller: _nameController,
              enabled: !_isUploadingImage,
              decoration: InputDecoration(
                labelText: 'Họ và tên',
                prefixIcon: const Icon(Icons.person_outline),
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
          onPressed: _isUploadingImage || _isSaving ? null : () => Navigator.pop(context),
          child: Text('Hủy', style: TextStyle(color: colorScheme.onSurfaceVariant)),
        ),
        ElevatedButton(
          onPressed: _isUploadingImage || _isSaving ? null : _handleSave,
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryGreen,
            disabledBackgroundColor: primaryGreen.withValues(alpha: 0.35),
            disabledForegroundColor: Colors.white70,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: _isUploadingImage
              ? const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white70,
                      ),
                    ),
                    SizedBox(width: 8),
                    Text('Đang tải ảnh...'),
                  ],
                )
              : _isSaving
                  ? const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white70,
                          ),
                        ),
                        SizedBox(width: 8),
                        Text('Đang lưu...'),
                      ],
                    )
                  : const Text('Lưu'),
        ),
      ],
    );
  }
}
