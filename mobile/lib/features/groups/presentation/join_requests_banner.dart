import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../data/group_invites_service.dart';
import '../../../core/widgets/snack_bar_now.dart';

final joinRequestsProvider = FutureProvider.autoDispose.family<List<JoinRequest>, String>((ref, groupId) {
  ref.refetchOnReconnect();
  return ref.watch(groupInvitesServiceProvider).listJoinRequests(groupId);
});

/// Banner cho trưởng nhóm: có người xin vào nhóm qua link/QR (nhóm bật duyệt). Bấm mở danh sách để duyệt / từ chối.
/// Không có yêu cầu, hoặc lỗi tải (mất mạng) thì ẩn — không chặn màn nhóm.
class JoinRequestsBanner extends ConsumerWidget {
  const JoinRequestsBanner({required this.groupId, super.key});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(joinRequestsProvider(groupId)).value ?? const <JoinRequest>[];
    if (requests.isEmpty) return const SizedBox.shrink();

    final text =
        requests.length == 1 ? '${requests.first.displayName} xin vào nhóm' : '${requests.length} người xin vào nhóm';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: Theme.of(context).colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showJoinRequestsSheet(context, groupId),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                const Icon(Icons.person_add_alt_1_rounded),
                const SizedBox(width: 12),
                Expanded(child: Text(text)),
                const Text('Xem'),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Danh sách người xin vào nhóm để duyệt / từ chối — mở từ banner hoặc từ thông báo GROUP_JOIN_REQUEST.
Future<void> showJoinRequestsSheet(BuildContext context, String groupId) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _JoinRequestsSheet(groupId: groupId),
    );

class _JoinRequestsSheet extends ConsumerStatefulWidget {
  const _JoinRequestsSheet({required this.groupId});

  final String groupId;

  @override
  ConsumerState<_JoinRequestsSheet> createState() => _JoinRequestsSheetState();
}

class _JoinRequestsSheetState extends ConsumerState<_JoinRequestsSheet> {
  final _busy = <String>{};

  Future<void> _respond(JoinRequest request, {required bool approve}) async {
    setState(() => _busy.add(request.id));
    final service = ref.read(groupInvitesServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      approve
          ? await service.approveJoinRequest(widget.groupId, request.id)
          : await service.rejectJoinRequest(widget.groupId, request.id);
      // Duyệt thì danh sách thành viên đổi — kéo lại nhóm từ máy chủ.
      if (approve) ref.read(groupSyncEngineProvider).refresh(widget.groupId);
      messenger.showSnackBarNow(SnackBar(
        content: Text(approve ? 'Đã thêm ${request.displayName} vào nhóm' : 'Đã từ chối ${request.displayName}'),
      ));
    } catch (error) {
      // Gồm cả "đã được xử lý" (người đó vào bằng QR, hoặc duyệt ở máy khác) — tải lại để thấy danh sách thật.
      messenger.showSnackBarNow(SnackBar(content: Text(userMessage(error))));
    } finally {
      ref.invalidate(joinRequestsProvider(widget.groupId));
      if (mounted) setState(() => _busy.remove(request.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final requests = ref.watch(joinRequestsProvider(widget.groupId)).value ?? const <JoinRequest>[];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text('Yêu cầu vào nhóm', style: Theme.of(context).textTheme.titleLarge),
            ),
            if (requests.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Không còn yêu cầu nào đang chờ.'),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final r in requests)
                    ListTile(
                      key: ValueKey('join-request-${r.id}'),
                      leading: CircleAvatar(
                        backgroundImage: r.avatarUrl == null ? null : NetworkImage(r.avatarUrl!),
                        child: r.avatarUrl == null && r.displayName.isNotEmpty
                            ? Text(r.displayName.characters.first.toUpperCase())
                            : null,
                      ),
                      title: Text(r.displayName),
                      subtitle: Text(formatActivityTime(r.createdAt)),
                      trailing: _busy.contains(r.id)
                          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Từ chối',
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () => _respond(r, approve: false),
                                ),
                                FilledButton.tonal(
                                  // Theme đặt nút Filled cao 48 và rộng hết — trong ListTile phải thu lại.
                                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                                  onPressed: () => _respond(r, approve: true),
                                  child: const Text('Duyệt'),
                                ),
                              ],
                            ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
