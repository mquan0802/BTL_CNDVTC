import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/money/money.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../../groups/data/groups_service.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../data/balances_service.dart';
import '../domain/my_member.dart';
import 'payment_qr_screen.dart';
import 'settlement_detail_screen.dart';
import 'settlement_error_messages.dart';
import 'settlement_providers.dart';

class SettlementPlanScreen extends ConsumerStatefulWidget {
  const SettlementPlanScreen({required this.group, super.key});

  final GroupDetail group;

  @override
  ConsumerState<SettlementPlanScreen> createState() => _SettlementPlanScreenState();
}

class _SettlementPlanScreenState extends ConsumerState<SettlementPlanScreen> {
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    // Mục 6 của spec: mở màn kế hoạch thì đồng bộ một lượt trước để trần số tiền đúng.
    if (ref.read(networkStatusProvider) != NetworkStatus.offline) {
      ref.read(groupSyncEngineProvider).refresh(widget.group.id);
    }
  }

  String _name(String memberId) {
    for (final m in widget.group.members) {
      if (m.id == memberId) return m.displayName;
    }
    return 'Thành viên';
  }

  String? _errorCodeText(Object e) {
    final inner = e is DioException ? e.error : e;
    return inner is ApiException ? inner.errorCode : null;
  }

  /// PAYMENT_QR_ACTIVE: máy chủ đã ghi sẵn số phút phải chờ trong câu báo — dùng nguyên văn.
  String _errorText(Object e) {
    final inner = e is DioException ? e.error : e;
    if (inner is ApiException && inner.errorCode == 'PAYMENT_QR_ACTIVE') return inner.message;
    return settlementErrorMessage(_errorCodeText(e));
  }

  /// Chạy một lệnh ghi: khóa nút trong lúc gửi, làm mới kho và gợi ý khi xong, báo lỗi nếu thất bại.
  Future<void> _run(String key, Future<void> Function() action) async {
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      await ref.read(groupSyncEngineProvider).refresh(widget.group.id, force: true);
      ref.invalidate(suggestionsProvider(widget.group.id));
    } catch (e) {
      final code = _errorCodeText(e);
      if (code == 'INVALID_TRANSITION' || code == 'AMOUNT_EXCEEDS_LIMIT') {
        await ref.read(groupSyncEngineProvider).refresh(widget.group.id, force: true);
      }
      messenger.showSnackBar(SnackBar(content: Text(_errorText(e))));
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  void _showAlgorithmInfo() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Về gợi ý thanh toán'),
        content: const Text(
          'Hệ thống gợi ý cách chuyển ít lần nhất bằng thuật toán xấp xỉ, '
          'nên có thể không phải phương án có ít giao dịch nhất tuyệt đối.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Đóng')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final scheme = Theme.of(context).colorScheme;
    final connectivity = ref.watch(connectivityStateProvider);
    final offline = connectivity != ConnectivityState.online;
    final myUserId = ref.watch(userProfileNotifierProvider).value?.id;
    final myMemberId = myMemberIdOf(group, myUserId);
    final finance = ref.watch(groupFinanceProvider(group.id)).value;
    // Máy chủ tính gợi ý cho cả nhóm (thuật toán cần số dư mọi người); màn chỉ hiện thẻ có mình.
    bool involvesMe(String from, String to) => myMemberId == null || from == myMemberId || to == myMemberId;
    final open = (ref.watch(openSettlementsProvider(group.id)).value ?? const <CachedSettlement>[])
        .where((s) => involvesMe(s.payerMemberId, s.payeeMemberId))
        .toList();
    final allSuggestions = ref.watch(suggestionsProvider(group.id));
    final suggestions = allSuggestions.whenData(
      (items) => items.where((s) => involvesMe(s.fromMemberId, s.toMemberId)).toList(),
    );
    final balanced = finance == null || finance.balances.values.every((v) => v == '0');
    final suggestionItems = suggestions.value ?? const <SettlementSuggestionItem>[];
    BigInt sumWhere(bool Function(SettlementSuggestionItem) test) =>
        suggestionItems.where(test).fold(BigInt.zero, (sum, s) => sum + parseMoney(s.amount));
    final toPay = sumWhere((s) => s.fromMemberId == myMemberId);
    final toReceive = sumWhere((s) => s.toMemberId == myMemberId);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Kế hoạch thanh toán', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            Row(
              children: [
                Container(width: 6, height: 6, decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text('Nhóm ${group.name}', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: 'Về thuật toán gợi ý',
            onPressed: _showAlgorithmInfo,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _OptimizeBanner(count: allSuggestions.value?.length ?? 0, balanced: balanced),
          if (offline) ...[
            const SizedBox(height: 8),
            Text(
              connectivity == ConnectivityState.deviceOffline
                  ? 'Cần có mạng để thực hiện'
                  : 'Không kết nối được máy chủ. Vui lòng thử lại sau.',
              style: TextStyle(color: scheme.error, fontSize: 12),
            ),
          ],
          const SizedBox(height: 12),
          if (!balanced) ...[
            Row(
              children: [
                Expanded(child: _StatTile(label: 'BẠN CẦN CHUYỂN', value: formatVndCompact(toPay.toString()))),
                const SizedBox(width: 12),
                Expanded(child: _StatTile(label: 'BẠN SẼ NHẬN', value: formatVndCompact(toReceive.toString()))),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (balanced && !open.any((s) => s.status == 'AWAITING_CONFIRMATION'))
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: const Center(child: Text('Nhóm đã cân bằng')),
            ),
          if (!balanced) ..._suggestionSection(suggestions, open, myMemberId, offline),
          ..._awaitingSection(open, myMemberId, offline),
        ],
      ),
      /*
      ========================================================================================
      [TẠM ĐÓNG NÚT TẠO YÊU CẦU THANH TOÁN]:
      Tạm thời đóng nút "Tạo yêu cầu thanh toán" (yêu cầu thanh toán tay giữa 2 cá nhân).
      Lý do:
      - Gợi ý thanh toán hệ thống (Settlement Suggestions) dùng để cân bằng công nợ nhóm từ các khoản chi.
      - Yêu cầu thanh toán tay do người dùng tạo có bản chất là đòi nợ cá nhân (chuyển nhầm, vay riêng ngoài nhóm).
      - Khi gộp chung vào bảng settlements, nếu người nợ trả theo gợi ý hệ thống (balance nhóm về 0)
        sau đó xác nhận tiếp yêu cầu thanh toán tay đang pending, hệ thống sẽ trừ tiếp và làm đảo nợ vô lý.
      
      Định hướng thiết kế tương lai:
      - Phát triển module riêng: "Đòi nợ / Nhắc nợ cá nhân" (Personal Debts) độc lập với số dư nhóm.
      ========================================================================================
      */
      bottomNavigationBar: null,
    );
  }

  List<Widget> _suggestionSection(
    AsyncValue<List<SettlementSuggestionItem>> suggestions,
    List<CachedSettlement> open,
    String? myMemberId,
    bool offline,
  ) {
    return [
      _SectionHeader(
        title: 'Gợi ý của hệ thống',
        count: suggestions.value?.length,
        trailing: 'Tối ưu nhất',
      ),
      suggestions.when(
        loading: () => const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: LinearProgressIndicator(),
        ),
        error: (e, _) => Text('Không tải được gợi ý: ${userMessage(e)}'),
        data: (items) => items.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: Text('Bạn không có khoản nào cần chuyển hoặc nhận')),
              )
            : Column(
                children: [for (final item in items) _suggestionCard(item, open, myMemberId, offline)],
              ),
      ),
      const SizedBox(height: 8),
    ];
  }

  /// QT-18: mỗi cặp thành viên chỉ có MỘT thanh toán đang mở. Thẻ gợi ý vì thế có ba dạng:
  /// - chưa có gì → tạo mới như thường;
  /// - đã bấm "Thanh toán" mở QR rồi thoát (PENDING mình trả) → tiếp tục đúng dòng đó, không tạo thêm;
  /// - đã báo chuyển, đang chờ xác nhận → làm mờ, khóa nút, nói rõ lý do.
  /// Chỉ ghép dòng CÙNG CHIỀU với gợi ý: dòng ngược chiều (nợ đã đảo sau khi người kia mở QR rồi bỏ dở)
  /// không thuộc gợi ý này — máy chủ tự hủy nó nếu mã đã hết hạn, hoặc báo số phút chờ nếu còn hạn.
  Widget _suggestionCard(
    SettlementSuggestionItem item,
    List<CachedSettlement> open,
    String? myMemberId,
    bool offline,
  ) {
    final mine = item.fromMemberId == myMemberId;
    CachedSettlement? existing;
    for (final s in open) {
      if (s.payerMemberId == item.fromMemberId && s.payeeMemberId == item.toMemberId) existing = s;
    }
    final resumable = existing != null && existing.status == 'PENDING' && existing.payerMemberId == myMemberId;
    final blocked = mine && existing != null && !resumable;
    final payKey = resumable ? existing.id : 'suggest-pay:${item.toMemberId}';
    final paidKey = resumable ? existing.id : 'suggest:${item.toMemberId}';

    final card = _TransferCard(
      from: _name(item.fromMemberId),
      to: _name(item.toMemberId),
      amount: item.amount,
      caption: blocked
          ? 'Đã báo chuyển, đang chờ ${_name(item.toMemberId)} xác nhận'
          : resumable
              ? 'Bạn đã mở mã QR ${formatVndForDisplay(existing.amount)} nhưng chưa báo đã chuyển'
              : 'Gợi ý chuyển khoản',
      actions: mine
          ? [
              FilledButton(
                onPressed: offline || blocked || _busy.contains(payKey)
                    ? null
                    : () => resumable ? _openPaymentQr(existing!) : _paySuggestion(item),
                child: const Text('Thanh toán'),
              ),
              OutlinedButton(
                onPressed: offline || blocked || _busy.contains(paidKey)
                    ? null
                    : () => _run(
                          paidKey,
                          () => resumable
                              ? ref.read(balancesServiceProvider).markPaid(existing!.id)
                              : ref.read(balancesServiceProvider).createManual(
                                    widget.group.id,
                                    toMemberId: item.toMemberId,
                                    amount: item.amount,
                                  ),
                        ),
                child: const Text('Tôi đã chuyển'),
              ),
            ]
          : const [],
    );
    if (!blocked) return card;

    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Opacity(opacity: 0.45, child: card),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Mỗi cặp thành viên chỉ có 1 thanh toán đang chờ. Đợi bên nhận xác nhận, '
                  'hoặc hủy thanh toán ở mục "Đang chờ xác nhận" để tạo lại.',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Đang chờ xác nhận (AWAITING_CONFIRMATION): bên nhận xác nhận hoặc từ chối; bên trả hủy (xem Vấn đề mở).
  List<Widget> _awaitingSection(List<CachedSettlement> open, String? myMemberId, bool offline) {
    final items = open.where((s) => s.status == 'AWAITING_CONFIRMATION').toList();
    if (items.isEmpty) return const [];
    return [
      _SectionHeader(title: 'Đang chờ xác nhận', count: items.length),
      for (final s in items)
        _TransferCard(
          from: _name(s.payerMemberId),
          to: _name(s.payeeMemberId),
          amount: s.amount,
          caption: 'Đã báo chuyển, chờ bên nhận xác nhận',
          actions: _actionButtons(s, [
            if (s.payeeMemberId == myMemberId) ...[
              _Action('Xác nhận đã nhận', (id) => ref.read(balancesServiceProvider).confirm(id), primary: true),
              _Action('Từ chối', (id) => ref.read(balancesServiceProvider).decline(id)),
            ],
            if (s.payerMemberId == myMemberId) _Action('Hủy', (id) => ref.read(balancesServiceProvider).cancel(id)),
          ], offline),
          onTap: () => _openDetail(s.id),
        ),
      const SizedBox(height: 8),
    ];
  }

  List<Widget> _actionButtons(CachedSettlement s, List<_Action> actions, bool offline) => [
        for (final a in actions)
          a.primary
              ? FilledButton(
                  onPressed: offline || _busy.contains(s.id) ? null : () => _run(s.id, () => a.call(s.id)),
                  child: Text(a.label),
                )
              : OutlinedButton(
                  onPressed: offline || _busy.contains(s.id) ? null : () => _run(s.id, () => a.call(s.id)),
                  child: Text(a.label),
                ),
      ];

  Future<void> _openPaymentQr(CachedSettlement s) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PaymentQrScreen(
          settlementId: s.id,
          amount: s.amount,
          payeeName: _name(s.payeeMemberId),
        ),
      ),
    );
    if (changed == true) {
      await ref.read(groupSyncEngineProvider).refresh(widget.group.id, force: true);
      ref.invalidate(suggestionsProvider(widget.group.id));
    }
  }

  /// Gợi ý → tạo thẳng một PENDING do mình là người trả, rồi mở QR luôn.
  Future<void> _paySuggestion(SettlementSuggestionItem item) async {
    final key = 'suggest-pay:${item.toMemberId}';
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));
    final messenger = ScaffoldMessenger.of(context);
    try {
      final detail = await ref.read(balancesServiceProvider).createSelfPay(
            widget.group.id,
            toMemberId: item.toMemberId,
            amount: item.amount,
          );
      if (!mounted) return;
      await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => PaymentQrScreen(
            settlementId: detail.id,
            amount: detail.amount,
            payeeName: _name(item.toMemberId),
          ),
        ),
      );
      await ref.read(groupSyncEngineProvider).refresh(widget.group.id, force: true);
      ref.invalidate(suggestionsProvider(widget.group.id));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(_errorText(e))));
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  void _openDetail(String settlementId) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SettlementDetailScreen(group: widget.group, settlementId: settlementId),
    ));
  }

  /*
  [TẠM ĐÓNG _openRequestSheet]:
  Future<void> _openRequestSheet(Map<String, String> balances, String myMemberId) async {
    final debtors = widget.group.members
        .where((m) => m.id != myMemberId && (balances[m.id] ?? '0').startsWith('-'))
        .toList();
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _RequestSheet(
        debtors: debtors,
        balances: balances,
        myMemberId: myMemberId,
        onSend: (toMemberId, amount) => ref.read(balancesServiceProvider).createRequest(
              widget.group.id,
              toMemberId: toMemberId,
              amount: amount,
            ),
      ),
    );
    if (sent == true) {
      await ref.read(groupSyncEngineProvider).refresh(widget.group.id, force: true);
      ref.invalidate(suggestionsProvider(widget.group.id));
    }
  }
  */
}

class _Action {
  const _Action(this.label, this.call, {this.primary = false});

  final String label;
  final Future<void> Function(String id) call;
  final bool primary;
}

/// Banner đầu màn: nêu rõ đây là gợi ý xấp xỉ, không hứa là phương án ít giao dịch nhất.
class _OptimizeBanner extends StatelessWidget {
  const _OptimizeBanner({required this.count, required this.balanced});

  final int count;
  final bool balanced;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final body = balanced
        ? 'Nhóm không còn công nợ cần thanh toán.'
        : 'Hệ thống gợi ý cách chuyển ít lần nhất. Toàn nhóm cần $count giao dịch để cân bằng công nợ.';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: scheme.primary,
            child: Icon(Icons.route_outlined, color: scheme.onPrimary, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'TỐI ƯU SỐ LẦN CHUYỂN',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text('Gợi ý xấp xỉ', style: TextStyle(fontSize: 11, color: scheme.primary)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(body, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, letterSpacing: 0.5, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.count, this.trailing});

  final String title;
  final int? count;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Row(
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          if (count != null && count! > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(10)),
              child: Text('$count', style: TextStyle(fontSize: 11, color: scheme.onPrimary, fontWeight: FontWeight.w600)),
            ),
          ],
          const Spacer(),
          if (trailing != null) Text(trailing!, style: TextStyle(fontSize: 12, color: scheme.primary)),
        ],
      ),
    );
  }
}

/// Thẻ một khoản chuyển: người trả → người nhận, số tiền đề xuất, và các nút thao tác.
/// Số tiền hiển thị đầy đủ, không đổi sang k, vì người dùng cần đúng số để chuyển.
class _TransferCard extends StatelessWidget {
  const _TransferCard({
    required this.from,
    required this.to,
    required this.amount,
    required this.caption,
    required this.actions,
    this.onTap,
  });

  final String from;
  final String to;
  final String amount;
  final String caption;
  final List<Widget> actions;

  /// Mở màn chi tiết — chỉ có khi thẻ đại diện một settlement thật (có id).
  /// Gợi ý của hệ thống chưa có id nên không tappable.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final card = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _PartyAvatar(name: from, color: scheme.tertiaryContainer),
                const SizedBox(width: 8),
                Expanded(child: Text(from, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                Icon(Icons.arrow_forward_rounded, size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(to, textAlign: TextAlign.end, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 8),
                _PartyAvatar(name: to, color: scheme.primaryContainer),
              ],
            ),
            const SizedBox(height: 4),
            Text(caption, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            Row(
              children: [
                Text('Số tiền đề xuất', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                const Spacer(),
                Text(formatVndForDisplay(amount), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ],
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 10),
              actions.first,
              if (actions.length > 1) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (var i = 1; i < actions.length; i++) ...[
                      if (i > 1) const SizedBox(width: 8),
                      Expanded(child: actions[i]),
                    ],
                  ],
                ),
              ],
            ],
          ],
        ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: onTap == null
          ? card
          : Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(borderRadius: BorderRadius.circular(14), onTap: onTap, child: card),
            ),
    );
  }
}

class _PartyAvatar extends StatelessWidget {
  const _PartyAvatar({required this.name, required this.color});

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 16,
      backgroundColor: color,
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
      ),
    );
  }
}

/*
========================================================================================
[TẠM ĐÓNG UI _RequestSheet VÀ _DebtorCard]:
Các widget giao diện này phục vụ form "Tạo yêu cầu thanh toán" nợ nhóm thủ công.
Tạm đóng để chuẩn bị cho việc tái cấu trúc thành màn hình "Nhắc nợ / Đòi nợ cá nhân" riêng biệt:
- Sẽ bổ sung trường: "Lý do đòi nợ" (Note), "Thời hạn", "Tài khoản nhận tiền VietQR cá nhân".
- Không bị ràng buộc bởi số dư nhóm (không áp dụng trần maxPayableAmount của nhóm).

/// Form tạo yêu cầu. Trần tính bằng `maxPayableAmount`; vượt trần thì nút gửi bị vô hiệu kèm lý do.
class _RequestSheet extends ConsumerStatefulWidget {
  const _RequestSheet({
    required this.debtors,
    required this.balances,
    required this.myMemberId,
    required this.onSend,
  });

  final List<GroupMember> debtors;
  final Map<String, String> balances;
  final String myMemberId;
  final Future<void> Function(String toMemberId, String amount) onSend;

  @override
  ConsumerState<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends ConsumerState<_RequestSheet> {
  GroupMember? _selected;
  final _amount = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  /// Lý do chưa gửi được, null khi đủ điều kiện. Luôn có lý do để người dùng biết vì sao nút tắt.
  String? _blockedReason(String cap, {required ConnectivityState connectivity}) {
    // QT-22: cấm cả hai trường hợp (máy mất mạng, hoặc máy chủ không với tới được),
    // nhưng người dùng cần biết đúng chuyện gì đang xảy ra — không gộp chung "cần mạng".
    if (connectivity == ConnectivityState.deviceOffline) return 'Cần có mạng để thực hiện';
    if (connectivity == ConnectivityState.serverDown) return 'Không kết nối được máy chủ. Vui lòng thử lại sau.';
    if (widget.debtors.isEmpty) return 'Không có thành viên nào đang nợ nhóm';
    if (_selected == null) return 'Chọn người cần trả';
    if (BigInt.parse(cap) == BigInt.zero) return 'Bạn không có khoản nào được nhận trong nhóm này';
    final raw = _amount.text.trim();
    if (raw.isEmpty) return 'Nhập số tiền';
    if (!isValidMoneyString(raw)) return 'Số tiền không hợp lệ';
    final value = parseMoney(raw);
    if (value <= BigInt.zero) return 'Số tiền phải lớn hơn 0';
    if (value > BigInt.parse(cap)) return 'Vượt mức tối đa ${formatVndForDisplay(cap)}';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final cap = selected == null
        ? '0'
        : maxPayableAmount(widget.balances[selected.id] ?? '0', widget.balances[widget.myMemberId] ?? '0');
    final connectivity = ref.watch(connectivityStateProvider);
    final reason = _blockedReason(cap, connectivity: connectivity);
    final canSend = reason == null && !_sending;

    final scheme = Theme.of(context).colorScheme;
    final labelStyle = TextStyle(fontSize: 12, letterSpacing: 0.6, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Tạo yêu cầu thanh toán', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Yêu cầu một thành viên đang nợ nhóm trả bạn', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 20),
          Text('NGƯỜI TRẢ', style: labelStyle),
          const SizedBox(height: 8),
          for (final m in widget.debtors)
            _DebtorCard(
              key: Key('debtor-${m.id}'),
              name: m.displayName,
              owed: (widget.balances[m.id] ?? '0').replaceFirst('-', ''),
              selected: _selected?.id == m.id,
              onTap: () => setState(() => _selected = m),
            ),
          const SizedBox(height: 16),
          Text('SỐ TIỀN ĐỀ XUẤT', style: labelStyle),
          const SizedBox(height: 4),
          TextField(
            key: const Key('amount'),
            controller: _amount,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(hintText: '0', border: InputBorder.none, suffixText: 'đ'),
            onChanged: (_) => setState(() {}),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(20)),
                child: Text(
                  selected == null ? 'Chọn người trả trước' : 'Tối đa ${formatVndCompact(cap)}',
                  style: TextStyle(fontSize: 12, color: scheme.onPrimaryContainer, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          if (reason != null) ...[
            const SizedBox(height: 8),
            Text(reason, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: scheme.error)),
          ],
          const SizedBox(height: 20),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: canSend ? _send : null,
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Gửi yêu cầu'),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _send() async {
    final selected = _selected!;
    setState(() => _sending = true);
    try {
      await widget.onSend(selected.id, _amount.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      final inner = e is DioException ? e.error : e;
      final code = inner is ApiException ? inner.errorCode : null;
      if (mounted) {
        setState(() => _sending = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(settlementErrorMessage(code))));
      }
    }
  }
}

/// Thẻ người trả: avatar chữ cái đầu, số đang nợ nhóm, viền xanh và dấu tích khi được chọn.
class _DebtorCard extends StatelessWidget {
  const _DebtorCard({
    required this.name,
    required this.owed,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String name;
  final String owed;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? scheme.primaryContainer.withValues(alpha: 0.4) : scheme.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? scheme.primary : scheme.outlineVariant, width: selected ? 1.5 : 1),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: scheme.primaryContainer,
                  child: Text(
                    name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                    style: TextStyle(fontWeight: FontWeight.w700, color: scheme.onPrimaryContainer),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('Đang nợ nhóm', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                Text(formatVndCompact(owed), style: TextStyle(fontWeight: FontWeight.w700, color: scheme.error)),
                const SizedBox(width: 8),
                Icon(
                  selected ? Icons.check_circle : Icons.circle_outlined,
                  color: selected ? scheme.primary : scheme.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
========================================================================================
*/
