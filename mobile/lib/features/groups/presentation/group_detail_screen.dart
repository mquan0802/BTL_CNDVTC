import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/formatters.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/money_text.dart';
import '../data/groups_service.dart';
import 'group_settings_sheet.dart';
import 'ledger_tab.dart';

final _groupDetailProvider = FutureProvider.autoDispose.family<GroupDetail, String>(
  (ref, groupId) => ref.watch(groupsServiceProvider).getDetail(groupId),
);

/// Màu vòng lặp cho avatar chữ cái đầu — không có ảnh đại diện thật cho mọi
/// thành viên nên tô màu ổn định theo vị trí trong danh sách.
const _avatarColors = [Color(0xFFEC407A), Color(0xFF5C6BC0), Color(0xFFFFA726), Color(0xFF26A69A), Color(0xFF8D6E63)];

/// Khoản chi mẫu — chưa có module chi tiêu ở backend nên fix cứng để dựng
/// giao diện trước (TODO(expenses): thay bằng GET /groups/:id/expenses thật).
class _FakeTransaction {
  const _FakeTransaction(this.icon, this.title, this.paidBy, this.time, this.peopleCount, this.amount, this.yourShare);
  final IconData icon;
  final String title;
  final String paidBy;
  final String time;
  final int peopleCount;
  final String amount;
  final String yourShare;
}

const _fakeTotalAmount = '4850000';
const _fakeLatestExpenseTime = 'Hôm qua, 19:30';

const _fakeTransactions = [
  _FakeTransaction(
    Icons.ramen_dining_rounded,
    'Lẩu Haidilao',
    'Nguyễn T.Hoài',
    'Hôm qua, 19:30',
    4,
    '-950000',
    'Bạn nợ: 237.500 đ',
  ),
  _FakeTransaction(
    Icons.hotel_rounded,
    'Homestay The Wildernest',
    'T',
    '2 ngày trước',
    4,
    '-2400000',
    'Bạn nợ: 600.000 đ',
  ),
  _FakeTransaction(
    Icons.moped_rounded,
    'Thuê xe máy 2 ngày',
    'TÚ',
    '2 ngày trước',
    2,
    '-500000',
    'Bạn nợ: 250.000 đ',
  ),
];

class GroupDetailScreen extends ConsumerWidget {
  const GroupDetailScreen({required this.groupId, super.key});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupAsync = ref.watch(_groupDetailProvider(groupId));

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        // heroTag: null — tắt Hero mặc định. FAB dùng chung 1 hero tag ngầm
        // định cho MỌI FloatingActionButton trong app; khi go_router build
        // lại các route trong ShellRoute (thay vì Navigator.push/pop kinh
        // điển), "chuyến bay" Hero đó có thể không khớp lại đúng nơi, khiến
        // FAB bị kẹt lại hiện đè lên cả các trang không liên quan (Trang chủ,
        // Nhóm, Hoạt động, Profile) sau khi rời màn chi tiết nhóm.
        heroTag: null,
        onPressed: () => context.push('${AppRoute.createExpense}?groupId=$groupId'),
        child: const Icon(Icons.add_rounded),
      ),
      body: AsyncValueView(
        value: groupAsync,
        onRetry: () => ref.invalidate(_groupDetailProvider(groupId)),
        data: (group) => _GroupDetailBody(group: group),
      ),
    );
  }
}

class _GroupDetailBody extends ConsumerWidget {
  const _GroupDetailBody({required this.group});

  final GroupDetail group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;

    return DefaultTabController(
      length: 4,
      child: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverAppBar(
            pinned: true,
            floating: true,
            title: Text(group.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            actions: [
              IconButton(
                tooltip: 'Cấu hình nhóm',
                icon: const Icon(Icons.settings_rounded),
                onPressed: () => showGroupSettingsSheet(
                  context,
                  group,
                  onGroupChanged: () => ref.invalidate(_groupDetailProvider(group.id)),
                  onGroupLeft: () => Navigator.of(context).pop(),
                ),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: _MembersRow(group: group),
              ),
            ),
          ),
        ],
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                children: [
                  _SummaryCard(colorScheme: colorScheme, memberCount: group.members.length),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => context.push('${AppRoute.createExpense}?groupId=${group.id}'),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Thêm khoản chi'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _comingSoon(context),
                          icon: const Icon(Icons.swap_horiz_rounded),
                          label: const Text('Giải quyết nợ'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 14),
                    labelColor: colorScheme.primary,
                    unselectedLabelColor: colorScheme.onSurfaceVariant,
                    indicatorColor: colorScheme.primary,
                    tabs: const [
                      Tab(text: 'Khoản chi'),
                      Tab(text: 'Số dư'),
                      Tab(text: 'Thống kê'),
                      Tab(text: 'Nhật ký'),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _TransactionsTab(onFilterTap: () => _comingSoon(context)),
                  const Center(child: Text('Sắp ra mắt')),
                  const Center(child: Text('Sắp ra mắt')),
                  LedgerTab(group: group),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _comingSoon(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tính năng đang được phát triển')));
  }
}

/// Hàng avatar thành viên (chồng mí) + số lượng + trạng thái nhóm.
class _MembersRow extends StatelessWidget {
  const _MembersRow({required this.group});

  final GroupDetail group;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final shown = group.members.take(4).toList();
    final isArchived = group.status == 'ARCHIVED';

    return Row(
      children: [
        SizedBox(
          width: shown.isEmpty ? 0 : 24.0 * (shown.length - 1) + 28,
          height: 28,
          child: Stack(
            children: [
              for (var i = 0; i < shown.length; i++)
                Positioned(
                  left: i * 24.0,
                  child: _MemberAvatar(member: shown[i], color: _avatarColors[i % _avatarColors.length]),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${group.members.length} thành viên',
            style: TextStyle(color: colorScheme.onSurfaceVariant, fontWeight: FontWeight.w500),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: isArchived ? colorScheme.surfaceContainerHighest : colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            isArchived ? 'Đã lưu trữ' : 'Đang diễn ra',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isArchived ? colorScheme.onSurfaceVariant : colorScheme.onPrimaryContainer,
            ),
          ),
        ),
      ],
    );
  }
}

class _MemberAvatar extends StatelessWidget {
  const _MemberAvatar({required this.member, required this.color});

  final GroupMember member;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final initial = member.displayName.isEmpty ? '?' : member.displayName[0].toUpperCase();
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(initial, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.colorScheme, required this.memberCount});

  final ColorScheme colorScheme;
  final int memberCount;

  @override
  Widget build(BuildContext context) {
    final perPerson = BigInt.parse(_fakeTotalAmount) ~/ BigInt.from(memberCount == 0 ? 1 : memberCount);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        // primaryContainer nhạt hơn primary rất nhiều (do Material 3 sinh nó
        // để làm nền, không phải để gradient) — dùng nó ở đây khiến nửa thẻ
        // nhạt dần và chữ trắng mất tương phản. Lerp về phía đen để cả hai
        // đầu gradient cùng "họ" độ đậm với primary, giữ chữ trắng luôn rõ.
        gradient: LinearGradient(
          colors: [colorScheme.primary, Color.lerp(colorScheme.primary, Colors.black, 0.35)!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'TỔNG CHI TIÊU NHÓM',
                style: TextStyle(color: colorScheme.onPrimary.withValues(alpha: 0.85), fontSize: 12, letterSpacing: 0.5),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colorScheme.onPrimary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('VND', style: TextStyle(color: colorScheme.onPrimary, fontSize: 10, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            formatVndForDisplay(_fakeTotalAmount),
            style: TextStyle(color: colorScheme.onPrimary, fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.schedule_rounded, size: 14, color: colorScheme.onPrimary.withValues(alpha: 0.85)),
                  const SizedBox(width: 4),
                  Text(
                    'Gần nhất: $_fakeLatestExpenseTime',
                    style: TextStyle(color: colorScheme.onPrimary.withValues(alpha: 0.85), fontSize: 12),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colorScheme.onPrimary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '~${formatVndForDisplay(perPerson.toString())}/người',
                  style: TextStyle(color: colorScheme.onPrimary, fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TransactionsTab extends StatelessWidget {
  const _TransactionsTab({required this.onFilterTap});

  final VoidCallback onFilterTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'GẦN ĐÂY',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: colorScheme.onSurfaceVariant),
            ),
            TextButton.icon(
              onPressed: onFilterTap,
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: const Text('Lọc & Tìm'),
            ),
          ],
        ),
        for (final tx in _fakeTransactions)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                  child: Icon(tx.icon, color: colorScheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tx.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(
                        'Đã trả bởi ${tx.paidBy} · ${tx.time}',
                        style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                      ),
                      Text(
                        'Chia ${tx.peopleCount} người',
                        style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    MoneyText(tx.amount, style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(tx.yourShare, style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant)),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
