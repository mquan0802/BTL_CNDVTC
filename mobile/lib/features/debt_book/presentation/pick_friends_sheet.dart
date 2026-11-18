import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/cache/expense_filter.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../friends/data/friends_service.dart';

/// Khớp giới hạn của POST /hidden-groups (1–20 người, không gồm chính mình).
const _maxFriends = 20;

final _pickableFriendsProvider = FutureProvider.autoDispose<List<Friend>>((ref) async {
  final friends = await ref.watch(friendsServiceProvider).getFriends();
  return [...friends]..sort((a, b) => foldVietnamese(a.displayName).compareTo(foldVietnamese(b.displayName)));
});

/// Chọn những người bạn cùng ghi khoản. Trả danh sách userId theo thứ tự chọn, hoặc null nếu đóng sheet.
Future<List<String>?> showPickFriendsSheet(BuildContext context) => showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _PickFriendsSheet(),
    );

class _PickFriendsSheet extends ConsumerStatefulWidget {
  const _PickFriendsSheet();

  @override
  ConsumerState<_PickFriendsSheet> createState() => _PickFriendsSheetState();
}

class _PickFriendsSheetState extends ConsumerState<_PickFriendsSheet> {
  final _picked = <String>[];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Ghi khoản với ai?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            Flexible(
              child: AsyncValueView<List<Friend>>(
                value: ref.watch(_pickableFriendsProvider),
                onRetry: () => ref.invalidate(_pickableFriendsProvider),
                empty: (friends) => friends.isEmpty,
                data: (friends) => ListView(
                  shrinkWrap: true,
                  children: [
                    for (final friend in friends)
                      CheckboxListTile(
                        value: _picked.contains(friend.id),
                        title: Text(friend.displayName, overflow: TextOverflow.ellipsis),
                        onChanged: !_picked.contains(friend.id) && _picked.length >= _maxFriends
                            ? null
                            : (checked) => setState(
                                  () => checked == true ? _picked.add(friend.id) : _picked.remove(friend.id),
                                ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _picked.isEmpty ? null : () => Navigator.of(context).pop(List.of(_picked)),
                  child: Text(_picked.isEmpty ? 'Chọn ít nhất một bạn' : 'Tiếp (${_picked.length})'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
