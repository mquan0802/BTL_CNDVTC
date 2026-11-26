import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/expense_filter.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../core/widgets/tab_header.dart';
import '../../groups/presentation/my_groups_screen.dart' show avatarPalette;
import '../../profile/presentation/user_profile_notifier.dart';
import '../../share_channels/presentation/share_link_bottom_sheet.dart';
import '../data/friends_service.dart';
import 'friend_debt_screen.dart';
import 'payment_history_screen.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Danh sách bạn bè xếp A→Z theo tên đã bỏ dấu (Đ đứng cạnh D, không bị dồn cuối).
final _friendsProvider = FutureProvider.autoDispose<List<Friend>>(
  (ref) async {
    ref.refetchOnReconnect();
    final friends = await ref.watch(friendsServiceProvider).getFriends();
    return [...friends]..sort((a, b) => foldVietnamese(a.displayName).compareTo(foldVietnamese(b.displayName)));
  },
);

/// Tab "Bạn bè" ở thanh điều hướng dưới — trước là tab con trong màn Nhóm.
class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final myId = ref.watch(userProfileNotifierProvider).value?.id;
    final friendCount = ref.watch(_friendsProvider).value?.length;

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TabHeader(
              title: Row(
                children: [
                  const Flexible(child: Text('Bạn bè')),
                  if (friendCount != null && friendCount > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$friendCount',
                        style:
                            TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: colorScheme.onPrimaryContainer),
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TabHeaderAction(
                  icon: Icons.person_add_alt_1_rounded,
                  tooltip: 'Mời bạn bè',
                  onPressed: myId == null ? null : () => showShareLinkBottomSheet(context, link: friendShareLink(myId)),
                ),
              ],
            ),
            const _FriendRequestsSection(),
            const Expanded(child: _FriendsTab()),
          ],
        ),
      ),
    );
  }
}

/// Lời mời kết bạn đang chờ: chấp nhận / từ chối ngay đầu tab. Không có lời mời, hoặc lỗi tải, thì ẩn hẳn.
class _FriendRequestsSection extends ConsumerStatefulWidget {
  const _FriendRequestsSection();

  @override
  ConsumerState<_FriendRequestsSection> createState() => _FriendRequestsSectionState();
}

class _FriendRequestsSectionState extends ConsumerState<_FriendRequestsSection> {
  final _busy = <String>{};

  Future<void> _respond(FriendRequest request, {required bool accept}) async {
    setState(() => _busy.add(request.id));
    final service = ref.read(friendsServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      accept ? await service.acceptRequest(request.id) : await service.declineRequest(request.id);
      if (accept) {
        ref.invalidate(_friendsProvider);
        ref.invalidate(friendDebtSummariesProvider);
        ref.invalidate(friendsCountProvider);
      }
      messenger.showSnackBarNow(SnackBar(
        content: Text(accept
            ? 'Bạn và ${request.sender.displayName} đã là bạn bè'
            : 'Đã từ chối lời mời của ${request.sender.displayName}'),
      ));
    } catch (error) {
      // Gồm cả "lời mời đã được xử lý" (trả lời ở máy khác) — tải lại để thấy danh sách thật.
      messenger.showSnackBarNow(SnackBar(content: Text(userMessage(error))));
    } finally {
      ref.invalidate(friendRequestsProvider);
      if (mounted) setState(() => _busy.remove(request.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final requests = ref.watch(friendRequestsProvider).value ?? const <FriendRequest>[];
    if (requests.isEmpty) return const SizedBox.shrink();
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Lời mời kết bạn (${requests.length})',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: colorScheme.onSurface),
          ),
          const SizedBox(height: 8),
          // Nhiều lời mời thì cuộn trong khung, không đẩy mất danh sách bạn bè bên dưới.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.35),
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: requests.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final r = requests[i];
                return Container(
                  key: ValueKey('friend-request-${r.id}'),
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundImage: r.sender.avatarUrl == null ? null : NetworkImage(r.sender.avatarUrl!),
                        child: r.sender.avatarUrl == null && r.sender.displayName.isNotEmpty
                            ? Text(r.sender.displayName.characters.first.toUpperCase())
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${r.sender.displayName} muốn kết bạn',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w600, color: colorScheme.onPrimaryContainer),
                        ),
                      ),
                      if (_busy.contains(r.id))
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      else ...[
                        IconButton(
                          tooltip: 'Từ chối',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => _respond(r, accept: false),
                        ),
                        FilledButton(
                          // Theme đặt nút Filled cao 48 và rộng hết — trong hàng phải thu lại.
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          onPressed: () => _respond(r, accept: true),
                          child: const Text('Chấp nhận'),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Lọc danh sách bạn theo chiều nợ.
enum _DebtFilter {
  all('Tất cả'),
  owesMe('Nợ bạn'),
  iOwe('Bạn nợ'),
  settled('Cân bằng');

  const _DebtFilter(this.label);
  final String label;

  bool matches(FriendDebtSummary? s) => switch (this) {
        _DebtFilter.all => true,
        _DebtFilter.owesMe => s != null && s.friendOwesMe,
        _DebtFilter.iOwe => s != null && !s.friendOwesMe,
        _DebtFilter.settled => s == null,
      };
}

class _FriendsTab extends ConsumerStatefulWidget {
  const _FriendsTab();

  @override
  ConsumerState<_FriendsTab> createState() => _FriendsTabState();
}

class _FriendsTabState extends ConsumerState<_FriendsTab> {
  String _query = '';
  _DebtFilter _filter = _DebtFilter.all;

  Future<void> _pickFilter() async {
    final picked = await showModalBottomSheet<_DebtFilter>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final f in _DebtFilter.values)
              ListTile(
                title: Text(f.label),
                trailing: f == _filter ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.of(sheetContext).pop(f),
              ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _filter = picked);
  }

  @override
  Widget build(BuildContext context) {
    return AsyncValueView<List<Friend>>(
      value: ref.watch(_friendsProvider),
      onRetry: () => ref.invalidate(_friendsProvider),
      loading: (_) => ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: const [SkeletonListTile(), SkeletonListTile(), SkeletonListTile()],
      ),
      data: (friends) {
        if (friends.isEmpty) return const _NoFriends();
        final colorScheme = Theme.of(context).colorScheme;
        final debts = ref.watch(friendDebtSummariesProvider);
        final debtByFriend = debts.value ?? const <String, FriendDebtSummary>{};
        final q = foldVietnamese(_query.trim());
        final visible = [
          for (final f in friends)
            if ((q.isEmpty || foldVietnamese(f.displayName).contains(q)) && _filter.matches(debtByFriend[f.id])) f,
        ];
        final withBalance = friends.where((f) => debtByFriend.containsKey(f.id)).length;

        return RefreshIndicator(
          onRefresh: () async {
            await Future.wait([
              ref.refresh(_friendsProvider.future),
              ref.refresh(friendDebtSummariesProvider.future),
            ]);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
            children: [
              if (debts.hasError)
                _DebtSummaryError(onRetry: () => ref.invalidate(friendDebtSummariesProvider))
              else
                _TotalCard(friends: friends, debts: debtByFriend),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: InputDecoration(
                        hintText: 'Tìm theo tên bạn bè',
                        prefixIcon: const Icon(Icons.search_rounded),
                        isDense: true,
                        filled: true,
                        fillColor: colorScheme.surface,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Lọc: ${_filter.label}',
                    isSelected: _filter != _DebtFilter.all,
                    onPressed: _pickFilter,
                    icon: const Icon(Icons.tune_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'DANH SÁCH LIÊN HỆ',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: colorScheme.onSurfaceVariant),
                    ),
                  ),
                  Text(
                    '$withBalance bạn đang có số dư',
                    style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Text(
                    'Không có bạn nào khớp',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                ),
              for (final friend in visible) ...[
                _FriendCard(
                  key: ValueKey(friend.id),
                  friend: friend,
                  summary: debtByFriend[friend.id],
                  palette: avatarPalette(colorScheme, friends.indexOf(friend)),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Thẻ tổng: số dư ròng với mọi bạn (tính trên máy từ số của từng người), dòng đối soát và lối vào Lịch sử.
class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.friends, required this.debts});

  final List<Friend> friends;
  final Map<String, FriendDebtSummary> debts;

  Future<void> _openAwaiting(BuildContext context, List<Friend> waiting) async {
    final friendId = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final f in waiting)
              ListTile(
                title: Text(f.displayName, overflow: TextOverflow.ellipsis),
                subtitle: Text('${debts[f.id]!.awaitingMyConfirmation} thanh toán chờ bạn xác nhận'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(sheetContext).pop(f.id),
              ),
          ],
        ),
      ),
    );
    if (friendId != null && context.mounted) await openFriendDebt(context, friendId);
  }

  @override
  Widget build(BuildContext context) {
    final net = debts.values.fold(BigInt.zero, (sum, d) => sum + BigInt.parse(d.netAmount));
    final waiting = [
      for (final f in friends)
        if ((debts[f.id]?.awaitingMyConfirmation ?? 0) > 0) f,
    ];
    final awaitingCount = waiting.fold(0, (sum, f) => sum + debts[f.id]!.awaitingMyConfirmation);
    final negative = net < BigInt.zero;
    // Đúng màu admin chọn (BrandColors), không phải primary đã bị Material 3 hạ tông; số âm giữ nền đỏ.
    final brand = BrandColors.of(context);
    final (Color top, Color bottom) = negative
        ? (const Color(0xFFB3261E), const Color(0xFF7A1A14))
        : (brand.fill, Color.lerp(brand.fill, Colors.black, 0.2)!);
    final onCard = negative ? Colors.white : brand.onFill;
    final dim = onCard.withValues(alpha: 0.8);
    final amount = formatVndForDisplay(net.abs().toString());

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [top, bottom]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            net == BigInt.zero
                ? 'SỐ DƯ VỚI BẠN BÈ'
                : negative
                    ? 'BẠN ĐANG NỢ BẠN BÈ'
                    : 'BẠN BÈ NỢ BẠN',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: dim),
          ),
          const SizedBox(height: 6),
          Text(
            net == BigInt.zero ? 'Đã cân bằng' : '${negative ? '−' : '+'}$amount',
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: onCard),
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: onCard.withValues(alpha: 0.2)),
          Row(
            children: [
              Icon(
                awaitingCount > 0 ? Icons.hourglass_top_rounded : Icons.verified_user_outlined,
                size: 18,
                color: dim,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: awaitingCount > 0
                    ? InkWell(
                        onTap: () => _openAwaiting(context, waiting),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'Có $awaitingCount thanh toán chờ bạn xác nhận',
                            style: TextStyle(
                              fontSize: 13,
                              color: onCard,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                              decorationColor: onCard,
                            ),
                          ),
                        ),
                      )
                    : Text('Tất cả thanh toán đã xác nhận', style: TextStyle(fontSize: 13, color: dim)),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: onCard),
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PaymentHistoryScreen())),
                child: const Text('Lịch sử →'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DebtSummaryError extends StatelessWidget {
  const _DebtSummaryError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('Chưa tải được tổng nợ bạn bè'),
          trailing: IconButton(
            tooltip: 'Thử lại',
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
          ),
        ),
      );
}

class _FriendCard extends ConsumerStatefulWidget {
  const _FriendCard({required this.friend, required this.palette, this.summary, super.key});

  final Friend friend;
  final (Color, Color) palette;
  final FriendDebtSummary? summary;

  @override
  ConsumerState<_FriendCard> createState() => _FriendCardState();
}

class _FriendCardState extends ConsumerState<_FriendCard> {
  bool _expanded = false;
  bool _reminding = false;
  bool _reminded = false;

  Future<void> _remind() async {
    setState(() => _reminding = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(friendsServiceProvider).remindDebt(widget.friend.id);
      if (mounted) setState(() => _reminded = true);
      messenger.showSnackBarNow(const SnackBar(content: Text('Đã gửi lời nhắc trả nợ')));
    } catch (error) {
      messenger.showSnackBarNow(SnackBar(content: Text(userMessage(error))));
    } finally {
      if (mounted) setState(() => _reminding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final friend = widget.friend;
    final summary = widget.summary;
    final since = friend.friendDate;
    final initialBox = Container(
      width: 48,
      height: 48,
      color: widget.palette.$1,
      alignment: Alignment.center,
      child: Text(
        friend.displayName.isEmpty ? '?' : friend.displayName[0].toUpperCase(),
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: widget.palette.$2),
      ),
    );

    final owesMe = summary?.friendOwesMe ?? false;
    final debtColor = owesMe ? colorScheme.primary : colorScheme.error;
    // "3 nhóm chung: Đà Lạt, Ăn uống…" — nhóm ẩn gọi là "Chi riêng" như mọi chỗ khác.
    final groupNames = [
      for (final g in summary?.sharedGroups ?? const <SharedDebtGroup>[]) g.hidden ? 'Chi riêng' : g.name
    ];
    final subtitle = groupNames.isNotEmpty
        ? '${groupNames.length} nhóm chung: ${groupNames.join(', ')}'
        : since != null
            ? 'Bạn bè từ ${formatDateForDisplay(since)}'
            : null;
    final badge = summary == null
        ? null
        : summary.awaitingMyConfirmation > 0
            ? ('Chờ xác nhận', colorScheme.tertiary)
            : !owesMe
                ? ('Cần trả', colorScheme.error)
                : null;
    final buttonStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      visualDensity: VisualDensity.compact,
    );

    // Bấm thẻ → màn "Nợ với X"; mũi tên xổ từng nguồn nợ ngay trên thẻ.
    return Material(
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: () => openFriendDebt(context, friend.id),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: friend.avatarUrl == null
                        ? initialBox
                        : Image.network(
                            friend.avatarUrl!,
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => initialBox,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                friend.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style:
                                    TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: colorScheme.onSurface),
                              ),
                            ),
                            if (badge != null) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: badge.$2.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  badge.$1,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: badge.$2),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (summary != null) ...[
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          owesMe ? 'CẦN NHẬN' : 'BẠN NỢ',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: debtColor),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${owesMe ? '+' : '−'}${formatVndForDisplay(BigInt.parse(summary.netAmount).abs().toString())}',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: debtColor),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (summary != null) ...[
            Divider(height: 1, indent: 14, endIndent: 14, color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              child: Row(
                children: [
                  Icon(Icons.layers_outlined, size: 16, color: colorScheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      describeDebtSources(summary.sharedGroups),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                    ),
                  ),
                  if (!owesMe)
                    OutlinedButton.icon(
                      style: buttonStyle,
                      onPressed: () => openFriendDebt(context, friend.id),
                      icon: const Icon(Icons.qr_code_rounded, size: 18),
                      label: const Text('Giải quyết nợ'),
                    )
                  else if (_reminded || summary.remindedToday)
                    OutlinedButton(style: buttonStyle, onPressed: null, child: const Text('Đã nhắc hôm nay'))
                  else
                    OutlinedButton.icon(
                      style: buttonStyle,
                      onPressed: _reminding ? null : _remind,
                      icon: const Icon(Icons.notifications_active_outlined, size: 18),
                      label: const Text('Nhắc nợ'),
                    ),
                  IconButton(
                    tooltip: _expanded ? 'Thu gọn' : 'Xem từng khoản nợ',
                    onPressed: () => setState(() => _expanded = !_expanded),
                    icon: Icon(_expanded ? Icons.expand_less_rounded : Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
          ],
          if (_expanded && summary != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: _ExpandedSources(friend: friend),
            ),
        ],
      ),
    );
  }
}

/// Phần xổ của thẻ bạn: từng nguồn nợ với đúng nút trả/xác nhận (dùng chung với màn "Nợ với X").
class _ExpandedSources extends ConsumerWidget {
  const _ExpandedSources({required this.friend});

  final Friend friend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(friendDebtDetailProvider(friend.id));
    return detail.when(
      loading: () => const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
      error: (e, _) => TextButton(
        onPressed: () => ref.invalidate(friendDebtDetailProvider(friend.id)),
        child: Text('${userMessage(e)} — Thử lại'),
      ),
      data: (d) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in d.sources) ...[
            FriendDebtSourceCard(source: s, friendName: friend.displayName),
            const SizedBox(height: 8),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => openFriendDebt(context, friend.id),
              child: const Text('Xem chi tiết'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Chưa có bạn: thay chữ "Chưa có dữ liệu" chung chung bằng lời mời gửi link kết bạn.
class _NoFriends extends ConsumerWidget {
  const _NoFriends();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final myId = ref.watch(userProfileNotifierProvider).value?.id;

    return Center(
      // Cuộn được: xoay ngang thì bề cao không đủ chứa cả khối.
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: colorScheme.primaryContainer, shape: BoxShape.circle),
              child: Icon(Icons.people_alt_outlined, size: 34, color: colorScheme.onPrimaryContainer),
            ),
            const SizedBox(height: 16),
            Text(
              'Chưa có bạn bè nào',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: colorScheme.onSurface),
            ),
            const SizedBox(height: 6),
            Text(
              'Gửi liên kết kết bạn qua Zalo, Messenger hoặc tin nhắn để mọi người thêm bạn.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: myId == null ? null : () => showShareLinkBottomSheet(context, link: friendShareLink(myId)),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
              label: const Text('Mời bạn bè', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}
