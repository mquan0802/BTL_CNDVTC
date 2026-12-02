import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/card_back_button.dart';
import '../../groups/data/groups_service.dart';
import '../data/balances_service.dart';
import '../domain/payable.dart';
import 'settlement_plan_screen.dart';

Future<void> _openSettlementPlan(BuildContext context, GroupDetail group) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SettlementPlanScreen(group: group)));

/// "Bạn cần trả" (spec 2026-11-14, Mục 5.2): người mình đang nợ trên mọi nhóm, phân trang ở máy chủ.
/// Bấm một dòng mở màn Kế hoạch thanh toán của nhóm đó — toàn bộ luồng trả tiền nằm ở màn ấy.
class PayablesScreen extends ConsumerStatefulWidget {
  const PayablesScreen({super.key, this.openPlan = _openSettlementPlan});

  /// Mở màn Kế hoạch thanh toán. Test thay hàm này để khỏi dựng cả màn đó.
  final Future<void> Function(BuildContext context, GroupDetail group) openPlan;

  @override
  ConsumerState<PayablesScreen> createState() => _PayablesScreenState();
}

class _PayablesScreenState extends ConsumerState<PayablesScreen> {
  static const _pageSize = 20;

  int _page = 1;
  PayablePage? _data;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref.read(balancesServiceProvider).listMyPayables(page: _page, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _goTo(int page) {
    _page = page;
    _load();
  }

  /// Có chi tiết nhóm trong máy → mở Kế hoạch thanh toán; chưa có (chưa từng mở nhóm) → mở trang nhóm.
  Future<void> _open(Payable item) async {
    final sub = ref.listenManual(groupDetailProvider(item.groupId).future, (_, __) {});
    GroupDetail? group;
    try {
      group = await sub.read();
    } catch (_) {
      group = null;
    } finally {
      sub.close();
    }
    if (!mounted) return;
    if (group == null) {
      await context.push('${AppRoute.groups}/${item.groupId}');
    } else {
      await widget.openPlan(context, group);
    }
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;
    final page = pageColor(Theme.of(context).colorScheme);
    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: page,
      appBar: AppBar(
        backgroundColor: page,
        centerTitle: false,
        leading: canPop ? const CardBackButton() : null,
        leadingWidth: 56,
        titleSpacing: canPop ? 4 : 20,
        title: const Text('Bạn cần trả', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      ),
      body: _body(offline),
    );
  }

  Widget _body(bool offline) {
    final data = _data;
    if (_loading && data == null) return const Center(child: CircularProgressIndicator());
    if (_error != null && data == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(offline ? 'Cần có mạng để xem danh sách' : userMessage(_error!), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
          ],
        ),
      );
    }
    if (data == null || data.total == 0) {
      return const EmptyStateView(
          message: 'Bạn không nợ ai — mọi khoản đã thanh toán xong', icon: Icons.task_alt_rounded);
    }

    final scheme = Theme.of(context).colorScheme;
    final hidden = ref.watch(amountsHiddenProvider);
    return Column(
      children: [
        if (_loading) const LinearProgressIndicator(),
        // Dải tổng nền đỏ nhạt: số tiền tô đậm màu nợ, nhãn "Cần thanh toán" bên phải.
        Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(
            // Pha đỏ lên nền thẻ (không lên nền trang xám) để ra hồng nhạt, không ngả nâu.
            color: Color.alphaBlend(scheme.error.withValues(alpha: 0.07), cardColor(scheme)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 14, color: scheme.onSurface),
                    children: [
                      const TextSpan(text: 'Tổng '),
                      TextSpan(
                        text: maskAmount(formatVndForDisplay(data.totalAmount), hidden: hidden),
                        style: TextStyle(fontWeight: FontWeight.w800, color: scheme.error),
                      ),
                      TextSpan(text: ' · ${data.total} khoản'),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: cardColor(scheme),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: scheme.error.withValues(alpha: 0.2)),
                ),
                child: Text(
                  'Cần thanh toán',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.error),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            itemCount: data.items.length,
            itemBuilder: (context, i) {
              final item = data.items[i];
              final url = item.avatarUrl;
              final hasAvatar = url != null && url.isNotEmpty;
              final (avatarBg, avatarFg) = avatarColors(i);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DecoratedBox(
                  decoration: cardDecoration(scheme),
                  child: Material(
                    type: MaterialType.transparency,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _open(item),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor: avatarBg,
                              foregroundColor: avatarFg,
                              backgroundImage: hasAvatar ? NetworkImage(url) : null,
                              child: hasAvatar
                                  ? null
                                  : Text(
                                      item.displayName.isEmpty ? '?' : item.displayName[0].toUpperCase(),
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.displayName,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.groupName,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              maskAmount(formatVndForDisplay(item.amount), hidden: hidden),
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: scheme.error),
                            ),
                            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        // Phân trang: viên thuốc trắng giữa đáy màn.
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12, top: 4),
            child: DecoratedBox(
              decoration: cardDecoration(scheme, radius: 24),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Trang trước',
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: !_loading && _page > 1 ? () => _goTo(_page - 1) : null,
                  ),
                  Text('Trang $_page / ${data.pageCount}', style: const TextStyle(fontSize: 13)),
                  IconButton(
                    tooltip: 'Trang sau',
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: !_loading && _page < data.pageCount ? () => _goTo(_page + 1) : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
