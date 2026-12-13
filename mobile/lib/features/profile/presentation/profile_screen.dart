import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/config/app_config.dart';
import '../../../core/error/app_failure.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/saved_image.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/coming_soon.dart';
import '../../../core/widgets/tab_header.dart';
import '../../bank_listener/data/bank_listener_bridge.dart';
import '../../ekyc/data/identity_service.dart';
import '../../ekyc/presentation/ekyc_screen.dart';
import '../../ekyc/presentation/step_up_dialog.dart';
import '../../bank_listener/presentation/listener_hints.dart';
import '../../feedback/presentation/feedback_form_screen.dart';
import '../../friends/data/friends_service.dart';
import '../../notifications/push/push_registrar.dart';
import '../../share_channels/presentation/share_link_bottom_sheet.dart';
import '../data/payout_account_service.dart';
import '../data/profile_storage.dart';
import '../domain/payout_account.dart';
import '../domain/theme_preference.dart';
import '../domain/user_profile.dart';
import 'theme_preference_ui.dart';
import 'user_profile_notifier.dart';
import '../../../core/widgets/snack_bar_now.dart';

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
          child: Text('Lỗi tải thông tin: ${userMessage(err)}'),
        ),
      ),
      data: (profile) {
        // Chỉ đọc màu từ ColorScheme của Theme — không tự tính lại theo
        // tùy chọn giao diện nữa. Theme (main.dart) đã là nguồn duy nhất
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
          body: SafeArea(
            child: Column(
              children: [
                TabHeader.text('Hồ sơ'),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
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
                            _buildIdentityTile(
                              context,
                              ref,
                              tileIconBg: tileIconBg,
                              tileIconColor: tileIconColor,
                              titleColor: titleColor,
                              subtitleColor: subtitleColor,
                            ),
                            Divider(height: 1, indent: 64, color: dividerColor),
                            _buildListTile(
                              icon: Icons.share_outlined,
                              iconBgColor: tileIconBg,
                              iconColor: tileIconColor,
                              title: 'Chia sẻ hồ sơ',
                              subtitle: 'Tổ chức tín dụng nào được xem hồ sơ uy tín của bạn',
                              titleColor: titleColor,
                              subtitleColor: subtitleColor,
                              onTap: () => context.push(AppRoute.creditSharing),
                            ),
                            Divider(height: 1, indent: 64, color: dividerColor),
                            _buildListTile(
                              icon: Icons.lock_outline_rounded,
                              iconBgColor: tileIconBg,
                              iconColor: tileIconColor,
                              title: 'Đổi mật khẩu',
                              subtitle: 'Cập nhật mật khẩu bảo mật tài khoản',
                              titleColor: titleColor,
                              subtitleColor: subtitleColor,
                              onTap: () => showComingSoon(context),
                            ),
                            Divider(height: 1, indent: 64, color: dividerColor),
                            _buildPayoutAccountTile(
                              context,
                              ref,
                              tileIconBg: tileIconBg,
                              tileIconColor: tileIconColor,
                              titleColor: titleColor,
                              subtitleColor: subtitleColor,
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
                                      color: colorScheme.primaryContainer,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      profile.currency,
                                      style: TextStyle(
                                        color: colorScheme.onPrimaryContainer,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(Icons.chevron_right, color: subtitleColor),
                                ],
                              ),
                              onTap: () => showComingSoon(context),
                            ),
                          ],
                        ),

                        const SizedBox(height: 24),

                        // Spec cổng lắng nghe Mục 9.5: trạng thái thật mỗi lần render, không theo cờ tự nhớ.
                        _buildCardGroup(
                          cardBg: cardBg,
                          borderColor: borderColor,
                          children: [
                            _buildListTile(
                              icon: Icons.notifications_active_outlined,
                              iconBgColor: tileIconBg,
                              iconColor: tileIconColor,
                              title: 'Tự động ghi nhận thanh toán',
                              subtitle: listenerTileSubtitle(
                                  ref.watch(listenerStatusProvider).value),
                              titleColor: titleColor,
                              subtitleColor: subtitleColor,
                              onTap: () => context.push(AppRoute.bankListener),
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
                              icon: profile.themePreference.icon,
                              iconBgColor: tileIconBg,
                              iconColor: tileIconColor,
                              title: 'Chế độ tối/sáng',
                              subtitle: profile.themePreference.label,
                              titleColor: titleColor,
                              subtitleColor: subtitleColor,
                              onTap: () => _pickThemePreference(
                                context,
                                ref,
                                profile.themePreference,
                              ),
                            ),
                            Divider(height: 1, indent: 64, color: dividerColor),
                            _buildListTile(
                              icon: Icons.notifications_none_rounded,
                              iconBgColor: tileIconBg,
                              iconColor: tileIconColor,
                              title: 'Thông báo',
                              subtitle: 'Chọn loại thông báo muốn nhận',
                              titleColor: titleColor,
                              subtitleColor: subtitleColor,
                              onTap: () => context.push(AppRoute.notificationSettings),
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
                              onTap: () => showComingSoon(context),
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
                            // Admin là người đọc phản hồi, không phải người gửi.
                            if (!profile.isAdmin) ...[
                              _buildListTile(
                                icon: Icons.rate_review_outlined,
                                iconBgColor: tileIconBg,
                                iconColor: tileIconColor,
                                title: 'Gửi phản hồi & đánh giá',
                                subtitle: 'Góp ý giúp ứng dụng tốt hơn',
                                titleColor: titleColor,
                                subtitleColor: subtitleColor,
                                onTap: () => Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                      builder: (_) => const FeedbackFormScreen()),
                                ),
                              ),
                              Divider(height: 1, indent: 64, color: dividerColor),
                            ],
                            _buildListTile(
                              icon: Icons.help_outline_rounded,
                              iconBgColor: tileIconBg,
                              iconColor: tileIconColor,
                              title: 'Trợ giúp',
                              subtitle: 'FAQs và liên hệ hỗ trợ khách hàng',
                              titleColor: titleColor,
                              subtitleColor: subtitleColor,
                              onTap: () => showComingSoon(context),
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
                              onTap: () => showComingSoon(context),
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

                        // Số build CI: biết máy đang chạy bản nào khi báo lỗi hay khi bị bắt cập nhật.
                        if (AppConfig.buildNumber.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Center(
                            child: Text(
                              'Bản build ${AppConfig.buildNumber}',
                              style: TextStyle(fontSize: 12, color: subtitleColor),
                            ),
                          ),
                        ],
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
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
    final deepLink = friendShareLink(profile.id);
    final friendsCountAsync = ref.watch(friendsCountProvider);
    final savedAvatar = ref.watch(savedAvatarProvider).value;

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
                    backgroundImage: profile.avatarUrl != null &&
                            profile.avatarUrl!.isNotEmpty
                        ? savedOrNetworkImage(savedAvatar, profile.avatarUrl!)
                        : null,
                    child:
                        profile.avatarUrl == null || profile.avatarUrl!.isEmpty
                            ? Text(
                                profile.name.isNotEmpty
                                    ? profile.name[0].toUpperCase()
                                    : 'U',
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
                      color: BrandColors.of(context).fill,
                      shape: BoxShape.circle,
                      border: Border.all(color: cardBg, width: 2),
                    ),
                    child: Icon(Icons.edit, size: 14, color: BrandColors.of(context).onFill),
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
                onTap: () => context.go(AppRoute.friends),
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
                    ScaffoldMessenger.of(context).showSnackBarNow(
                      const SnackBar(
                          content: Text('Đã sao chép liên kết kết bạn')),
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

  /// Tile "Xác minh danh tính" (eKYC EK-01): chưa xác minh thì mở luồng chụp CCCD + chân dung,
  /// đã xác minh thì xem họ tên theo CCCD và huỷ được.
  Widget _buildIdentityTile(
    BuildContext context,
    WidgetRef ref, {
    required Color tileIconBg,
    required Color tileIconColor,
    required Color titleColor,
    required Color subtitleColor,
  }) {
    final status = ref.watch(identityStatusProvider);
    final verified = status.value?.isVerified ?? false;
    return _buildListTile(
      icon: verified ? Icons.verified_user_rounded : Icons.verified_user_outlined,
      iconBgColor: tileIconBg,
      iconColor: tileIconColor,
      title: 'Xác minh danh tính',
      subtitle: status.when(
        loading: () => 'Đang tải...',
        error: (err, stack) => 'Không tải được — chạm để thử lại',
        data: (s) => s.isVerified ? 'Đã xác minh · ${s.legalName}' : 'Chưa xác minh — cần để có hồ sơ uy tín',
      ),
      titleColor: titleColor,
      subtitleColor: subtitleColor,
      onTap: () async {
        final current = status.value;
        if (current == null) {
          ref.invalidate(identityStatusProvider);
        } else if (current.isVerified) {
          await showIdentityDetailsDialog(context, ref, current);
        } else {
          await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const EkycScreen()));
          ref.invalidate(identityStatusProvider);
        }
      },
    );
  }

  /// Tile "Tài khoản nhận tiền" — đọc `payoutAccountProvider` riêng, không
  /// qua `UserProfileNotifier`. Đang hiện bản lưu mà chưa kiểm được với máy chủ
  /// (mất mạng) thì có icon chưa đồng bộ ở cuối dòng.
  Widget _buildPayoutAccountTile(
    BuildContext context,
    WidgetRef ref, {
    required Color tileIconBg,
    required Color tileIconColor,
    required Color titleColor,
    required Color subtitleColor,
  }) {
    final payoutAsync = ref.watch(payoutAccountProvider);

    return payoutAsync.when(
      loading: () => _buildListTile(
        icon: Icons.account_balance_outlined,
        iconBgColor: tileIconBg,
        iconColor: tileIconColor,
        title: 'Tài khoản nhận tiền',
        subtitle: 'Đang tải...',
        titleColor: titleColor,
        subtitleColor: subtitleColor,
        trailing: const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      error: (err, stack) => _buildListTile(
        icon: Icons.account_balance_outlined,
        iconBgColor: tileIconBg,
        iconColor: tileIconColor,
        title: 'Tài khoản nhận tiền',
        subtitle: 'Không tải được — chạm để thử lại',
        titleColor: titleColor,
        subtitleColor: subtitleColor,
        onTap: () => ref.invalidate(payoutAccountProvider),
      ),
      data: (cached) {
        final account = cached.data;
        return _buildListTile(
          icon: Icons.account_balance_outlined,
          iconBgColor: tileIconBg,
          iconColor: tileIconColor,
          title: 'Tài khoản nhận tiền',
          subtitle: account == null
              ? 'Chưa thiết lập — cần để nhận thanh toán tự động qua QR'
              : '${account.bankCode} •• ${_lastDigits(account.accountNumber)}',
          titleColor: titleColor,
          subtitleColor: subtitleColor,
          trailing: cached.fromCache
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: 'Chưa đồng bộ',
                      child: Icon(Icons.cloud_off_rounded,
                          size: 18, color: subtitleColor),
                    ),
                    Icon(Icons.chevron_right,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ],
                )
              : null,
          onTap: () => _showEditPayoutAccountDialog(context, ref, account),
        );
      },
    );
  }

  /// 4 số cuối để hiện gợi nhớ mà không phô hết số tài khoản trên danh sách.
  String _lastDigits(String accountNumber) => accountNumber.length <= 4
      ? accountNumber
      : accountNumber.substring(accountNumber.length - 4);

  void _showEditPayoutAccountDialog(
    BuildContext context,
    WidgetRef ref,
    PayoutAccount? currentAccount,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) =>
          _EditPayoutAccountDialog(currentAccount: currentAccount),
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
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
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

  Future<void> _pickThemePreference(
    BuildContext context,
    WidgetRef ref,
    ThemePreference current,
  ) async {
    final picked = await showModalBottomSheet<ThemePreference>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text(
                'Giao diện',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            for (final option in ThemePreference.values)
              ListTile(
                leading: Icon(option.icon),
                title: Text(option.label),
                subtitle: Text(option.description),
                selected: option == current,
                trailing: option == current ? const Icon(Icons.check) : null,
                onTap: () => Navigator.of(context).pop(option),
              ),
          ],
        ),
      ),
    );
    if (picked != null && picked != current) {
      await ref
          .read(userProfileNotifierProvider.notifier)
          .setThemePreference(picked);
    }
  }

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
            child: Text('Hủy',
                style: TextStyle(color: colorScheme.onSurfaceVariant)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              // Hộp chờ không đóng được: cho biết app đang làm việc (mất mạng có thể mất vài giây) và chặn
              // bấm đăng xuất lần nữa.
              unawaited(showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => const PopScope(
                  canPop: false,
                  child: AlertDialog(
                    content: Row(
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(width: 16),
                        Expanded(child: Text('Đang đăng xuất...')),
                      ],
                    ),
                  ),
                ),
              ));
              try {
                // Huỷ token push TRƯỚC: lệnh huỷ cần JWT, mà signOut() xoá JWT ở cuối. Không bao giờ ném.
                await ref.read(pushRegistrarProvider).unregister();
                await ref.read(authServiceProvider).signOut();
                await ref.read(profileStorageProvider).clear();
                await ref.read(localStoreProvider).clearAll();
                ref.invalidate(authStatusProvider);
                ref.invalidate(userProfileNotifierProvider);
              } finally {
                if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
              }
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
  static const _maxAvatarBytes = 5 * 1024 * 1024;

  late TextEditingController _nameController;

  String? _uploadedAvatarUrl;
  XFile? _pickedImage;
  Uint8List? _pickedImageBytes;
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

  bool get _nameEmpty => _nameController.text.trim().isEmpty;

  Future<void> _handleSave() async {
    setState(() => _isSaving = true);
    try {
      var avatarUrl = _uploadedAvatarUrl;
      if (_pickedImage != null) {
        setState(() => _isUploadingImage = true);
        avatarUrl = await _uploadImage(_pickedImage!);
      }

      await widget.ref.read(userProfileNotifierProvider.notifier).updateProfile(
            name: _nameController.text.trim(),
            avatarUrl: avatarUrl,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(
          SnackBar(
            content: Text('Lỗi cập nhật hồ sơ: ${userMessage(e)}'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _isUploadingImage = false;
        });
      }
    }
  }

  /// Chỉ chọn ảnh để xem trước — chưa upload lên Cloudinary.
  Future<void> _pickImage() async {
    void showError(String message) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBarNow(
        SnackBar(content: Text(message), backgroundColor: Theme.of(context).colorScheme.error),
      );
    }

    final XFile? pickedFile;
    final Uint8List bytes;
    try {
      // Thu nhỏ ngay khi chọn: ảnh gốc của máy ảnh điện thoại thường vượt 5MB.
      pickedFile = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024, imageQuality: 80);
      if (pickedFile == null) return;
      bytes = await pickedFile.readAsBytes();
    } catch (e) {
      // Bị từ chối quyền truy cập ảnh, thư viện ảnh lỗi...
      showError('Không mở được thư viện ảnh. Hãy kiểm tra quyền truy cập ảnh rồi thử lại.');
      return;
    }
    if (bytes.length > _maxAvatarBytes) {
      showError('Ảnh vượt quá giới hạn 5MB');
      return;
    }
    if (!mounted) return;
    setState(() {
      _pickedImage = pickedFile;
      _pickedImageBytes = bytes;
    });
  }

  /// Upload ảnh đã chọn lên Cloudinary qua API POST /upload/image, trả về URL.
  Future<String> _uploadImage(XFile file) async {
    final dio = widget.ref.read(dioProvider);
    final bytes = await file.readAsBytes();
    if (bytes.length > _maxAvatarBytes) {
      throw Exception('Ảnh vượt quá giới hạn 5MB');
    }
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: file.name),
    });
    final response = await dio.post<Map<String, dynamic>>(
      '/upload/image',
      data: formData,
    );

    final payload = response.data ?? {};
    final data = payload['data'] is Map<String, dynamic>
        ? payload['data'] as Map<String, dynamic>
        : payload;

    final imageUrl = data['secure_url'] as String? ?? data['url'] as String?;
    if (imageUrl == null || imageUrl.isEmpty) {
      throw Exception('Không lấy được đường dẫn ảnh sau khi tải lên');
    }
    return imageUrl;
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
              onTap: _isUploadingImage || _isSaving ? null : _pickImage,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircleAvatar(
                    radius: 44,
                    backgroundColor: primaryGreen.withValues(alpha: 0.1),
                    backgroundImage: _pickedImageBytes != null
                        ? MemoryImage(_pickedImageBytes!)
                        : (_uploadedAvatarUrl != null &&
                                _uploadedAvatarUrl!.isNotEmpty
                            ? NetworkImage(_uploadedAvatarUrl!)
                            : null) as ImageProvider?,
                    child: _pickedImageBytes == null &&
                            (_uploadedAvatarUrl == null ||
                                _uploadedAvatarUrl!.isEmpty)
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
                          border:
                              Border.all(color: colorScheme.surface, width: 2),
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
                  : (_pickedImage != null
                      ? 'Ảnh sẽ được tải lên khi bấm "Lưu"'
                      : 'Chạm vào ảnh để thay đổi'),
              style: TextStyle(
                fontSize: 12,
                color: _isUploadingImage
                    ? primaryGreen
                    : colorScheme.onSurfaceVariant,
                fontWeight:
                    _isUploadingImage ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            const SizedBox(height: 20),

            // Field: Họ tên
            TextField(
              controller: _nameController,
              enabled: !_isUploadingImage,
              maxLength: 100, // khớp UpdateUserDto.displayName ở backend
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Họ và tên',
                errorText: _nameEmpty ? 'Vui lòng nhập họ và tên' : null,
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
          onPressed: _isUploadingImage || _isSaving
              ? null
              : () => Navigator.pop(context),
          child: Text('Hủy',
              style: TextStyle(color: colorScheme.onSurfaceVariant)),
        ),
        ElevatedButton(
          onPressed: _isUploadingImage || _isSaving || _nameEmpty ? null : _handleSave,
          style: ElevatedButton.styleFrom(
            backgroundColor: BrandColors.of(context).fill,
            disabledBackgroundColor: BrandColors.of(context).fill.withValues(alpha: 0.35),
            disabledForegroundColor: BrandColors.of(context).onFill.withValues(alpha: 0.7),
            foregroundColor: BrandColors.of(context).onFill,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: _isUploadingImage
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: BrandColors.of(context).onFill.withValues(alpha: 0.7),
                      ),
                    ),
                    SizedBox(width: 8),
                    Text('Đang tải ảnh...'),
                  ],
                )
              : _isSaving
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: BrandColors.of(context).onFill.withValues(alpha: 0.7),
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

/// Dialog chỉnh sửa tài khoản nhận tiền — bank từ `GET /users/banks`, số tài
/// khoản; tên chủ tài khoản lấy theo họ tên CCCD (eKYC EK-02). Lưu gọi
/// `PUT /users/me/payout-account` (đổi số thì quét mặt xác nhận) rồi làm mới
/// `payoutAccountProvider` để tile tự cập nhật.
class _EditPayoutAccountDialog extends ConsumerStatefulWidget {
  const _EditPayoutAccountDialog({required this.currentAccount});

  final PayoutAccount? currentAccount;

  @override
  ConsumerState<_EditPayoutAccountDialog> createState() =>
      _EditPayoutAccountDialogState();
}

class _EditPayoutAccountDialogState
    extends ConsumerState<_EditPayoutAccountDialog> {
  late final TextEditingController _accountNumberController;
  String? _selectedBankCode;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _selectedBankCode = widget.currentAccount?.bankCode;
    _accountNumberController =
        TextEditingController(text: widget.currentAccount?.accountNumber ?? '');
  }

  @override
  void dispose() {
    _accountNumberController.dispose();
    super.dispose();
  }

  bool _isListedBank(List<Bank> banks) =>
      banks.any((bank) => bank.code == _selectedBankCode);

  /// Họ tên CCCD dạng tên chủ tài khoản; `null` khi chưa eKYC — máy chủ không cho khai báo.
  String? get _accountName => ref.read(identityStatusProvider).value?.bankAccountName;

  bool get _canSave =>
      _accountName != null &&
      _isListedBank(ref.read(_banksProvider).value ?? const []) &&
      _accountNumberController.text.trim().isNotEmpty;

  Future<void> _handleSave() async {
    final accountName = _accountName;
    if (!_canSave || accountName == null) return;
    setState(() => _isSaving = true);
    try {
      if (!await _save(accountName)) return;
      await reloadPayoutAccount(ref);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBarNow(
          SnackBar(
            content:
                Text('Lỗi cập nhật tài khoản nhận tiền: ${userMessage(e)}'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// Đổi sang số khác thì máy chủ đòi quét mặt (EK-02): quét xong gửi lại kèm token. `false` = người dùng huỷ quét.
  Future<bool> _save(String accountName, {String? stepUpToken}) async {
    try {
      await ref.read(payoutAccountServiceProvider).upsertPayoutAccount(
            bankCode: _selectedBankCode!,
            accountNumber: _accountNumberController.text.trim(),
            accountName: accountName,
            stepUpToken: stepUpToken,
          );
      return true;
    } catch (e) {
      final code = apiErrorCode(e);
      if (stepUpToken != null || !mounted || (code != 'STEP_UP_REQUIRED' && code != 'STEP_UP_INVALID')) rethrow;
      final token = await showStepUpDialog(
        context,
        purpose: stepUpPurposePayoutChange,
        reason: 'Bạn đang đổi tài khoản nhận tiền. Quét khuôn mặt để chắc chắn đó là bạn.',
      );
      return token != null && await _save(accountName, stepUpToken: token);
    }
  }

  @override
  Widget build(BuildContext context) {
    final banksAsync = ref.watch(_banksProvider);
    final identity = ref.watch(identityStatusProvider).value;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Tài khoản nhận tiền'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Cần thiết lập để nhận thanh toán tự động qua mã QR trong nhóm.',
              style: TextStyle(fontSize: 13),
            ),
            if (identity != null && !identity.isVerified) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Cần xác minh danh tính (eKYC) trước khi khai báo tài khoản nhận tiền.'),
                    TextButton(
                      onPressed: () async {
                        await Navigator.of(context)
                            .push<void>(MaterialPageRoute(builder: (_) => const EkycScreen()));
                        ref.invalidate(identityStatusProvider);
                      },
                      child: const Text('Xác minh ngay'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            banksAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Text(
                  'Không tải được danh sách ngân hàng: ${userMessage(err)}'),
              data: (banks) => banks.isEmpty
                  ? const Text(
                      'Chưa có ngân hàng nào được cấu hình đọc thông báo. '
                      'Hãy báo quản trị viên thêm ngân hàng của bạn.')
                  : DropdownButtonFormField<String>(
                    // Ngân hàng đang lưu có thể không còn trong danh sách (quản trị viên tắt quy tắc):
                    // để trống cho người dùng chọn lại, giữ nguyên thì dropdown lỗi vì giá trị không có trong items.
                    initialValue: _isListedBank(banks) ? _selectedBankCode : null,
                    decoration: InputDecoration(
                      labelText: 'Ngân hàng',
                      border: const OutlineInputBorder(),
                      helperText: _selectedBankCode != null && !_isListedBank(banks)
                          ? 'Ngân hàng đang lưu ($_selectedBankCode) chưa tự ghi nhận được thanh toán — hãy chọn lại'
                          : 'Chỉ gồm ngân hàng app đọc được thông báo tiền vào',
                      helperMaxLines: 2,
                    ),
                    items: [
                      for (final bank in banks)
                        DropdownMenuItem(value: bank.code, child: Text(bank.name)),
                    ],
                    onChanged: (value) => setState(() => _selectedBankCode = value),
                  ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _accountNumberController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                  labelText: 'Số tài khoản', border: OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            if (identity?.bankAccountName case final name?)
              TextFormField(
                key: ValueKey(name),
                initialValue: name,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'Tên chủ tài khoản',
                  helperText: 'Theo họ tên trên CCCD — tài khoản ngân hàng phải đứng tên bạn',
                  helperMaxLines: 2,
                  border: OutlineInputBorder(),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _isSaving || !_canSave ? null : _handleSave,
          child: _isSaving
              // Nút đang khóa (nền xám): vòng xoay giữ màu chủ đạo mặc định cho dễ thấy.
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Lưu'),
        ),
      ],
    );
  }
}

/// Danh sách ngân hàng cho dropdown — tĩnh, không đổi trong một phiên dùng
/// app, nên không cần `autoDispose` hay làm mới sau khi lưu.
final _banksProvider = FutureProvider<List<Bank>>((ref) {
  ref.refetchOnReconnect();
  return ref.watch(payoutAccountServiceProvider).getBanks();
});
