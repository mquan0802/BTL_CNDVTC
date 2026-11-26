import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../friends/data/friends_service.dart';
import '../../groups/data/group_invites_service.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Mở từ link mời vào nhóm — `splitmate://app/invite/<token>` (trang https của backend chuyển sang).
class InviteLinkScreen extends ConsumerWidget {
  const InviteLinkScreen({super.key, required this.token});

  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.read(groupInvitesServiceProvider);
    return _LinkLanding(
      title: 'Lời mời vào nhóm',
      icon: Icons.group_add_rounded,
      load: () async {
        final preview = await service.previewInvite(token);
        return (preview.groupName, '${preview.memberCount} thành viên');
      },
      actionLabel: 'Tham gia nhóm',
      act: (context) async {
        final groupId = await service.acceptInvite(token);
        if (!context.mounted) return;
        if (groupId != null) {
          context.go('${AppRoute.groups}/$groupId');
        } else {
          _finish(context, 'Đã gửi yêu cầu vào nhóm — chờ trưởng nhóm duyệt');
        }
      },
    );
  }
}

/// Mở từ link kết bạn — `splitmate://app/friend/<userId>`.
class FriendLinkScreen extends ConsumerWidget {
  const FriendLinkScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.read(friendsServiceProvider);
    return _LinkLanding(
      title: 'Lời mời kết bạn',
      icon: Icons.person_add_alt_1_rounded,
      load: () async {
        final user = await service.previewFriendLink(userId);
        return (user.displayName, 'Gửi lời mời kết bạn tới tài khoản này?');
      },
      actionLabel: 'Kết bạn',
      act: (context) async {
        await service.sendFriendRequest(userId);
        if (context.mounted) _finish(context, 'Đã gửi lời mời kết bạn');
      },
    );
  }
}

void _finish(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(message)));
  context.go(AppRoute.home);
}

class _LinkLanding extends StatefulWidget {
  const _LinkLanding({
    required this.title,
    required this.icon,
    required this.load,
    required this.actionLabel,
    required this.act,
  });

  final String title;
  final IconData icon;

  /// Trả (tiêu đề, mô tả) để hiển thị; lỗi (link hết hạn, bị thu hồi…) hiện qua AppErrorView.
  final Future<(String, String)> Function() load;
  final String actionLabel;
  final Future<void> Function(BuildContext context) act;

  @override
  State<_LinkLanding> createState() => _LinkLandingState();
}

class _LinkLandingState extends State<_LinkLanding> {
  late Future<(String, String)> _preview = widget.load();
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.act(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBarNow(SnackBar(content: Text(userMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          tooltip: 'Đóng',
          onPressed: () => context.go(AppRoute.home),
        ),
      ),
      body: FutureBuilder<(String, String)>(
        future: _preview,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return AppErrorView(
              failure: snapshot.error,
              onRetry: () => setState(() => _preview = widget.load()),
            );
          }
          final data = snapshot.data;
          if (data == null) return const Center(child: CircularProgressIndicator());
          final (heading, detail) = data;
          final textTheme = Theme.of(context).textTheme;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.icon, size: 56, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 16),
                  Text(heading, style: textTheme.titleLarge, textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  Text(detail, style: textTheme.bodyMedium, textAlign: TextAlign.center),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy ? null : _run,
                    child: _busy
                        ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(widget.actionLabel),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
