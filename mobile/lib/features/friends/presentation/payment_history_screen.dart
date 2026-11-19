import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/widgets/app_error_view.dart';
import '../data/friends_service.dart';

/// Lịch sử thanh toán (nút "Lịch sử" ở tab Bạn bè): mọi thanh toán đã hoàn tất mà mình trả hoặc nhận, ở mọi nhóm và
/// Chi riêng. Mới nhất trước, cuộn tới cuối thì tải trang sau theo con trỏ.
class PaymentHistoryScreen extends ConsumerStatefulWidget {
  const PaymentHistoryScreen({super.key});

  @override
  ConsumerState<PaymentHistoryScreen> createState() => _PaymentHistoryScreenState();
}

class _PaymentHistoryScreenState extends ConsumerState<PaymentHistoryScreen> {
  final _items = <FriendPayment>[];
  String? _cursor;
  bool _loading = true;
  bool _done = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _items.clear();
      _cursor = null;
      _done = false;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref.read(friendsServiceProvider).listPayments(cursor: _cursor);
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _cursor = page.nextCursor;
        _done = page.nextCursor == null;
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Lịch sử thanh toán')),
      body: _items.isEmpty && _error != null
          ? AppErrorView(failure: _error!, onRetry: () => _load(reset: true))
          : _items.isEmpty && _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: () => _load(reset: true),
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.metrics.extentAfter < 300 && !_loading && !_done && _error == null) _load();
                      return false;
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                      children: [
                        if (_items.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 64),
                            child: Text(
                              'Chưa có thanh toán nào hoàn tất.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        for (final p in _items) _PaymentTile(payment: p),
                        if (_loading)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        if (_error != null)
                          TextButton(onPressed: _load, child: Text('${userMessage(_error!)} — Thử lại')),
                      ],
                    ),
                  ),
                ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.payment});

  final FriendPayment payment;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = payment;
    final amount = formatVndForDisplay(p.amount);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: CircleAvatar(
        backgroundColor: p.paidByMe ? scheme.errorContainer : scheme.primaryContainer,
        child: Icon(p.paidByMe ? Icons.north_east_rounded : Icons.south_west_rounded, size: 20),
      ),
      title: Text(
        p.paidByMe ? 'Bạn đã trả ${p.counterpartName}' : '${p.counterpartName} đã trả bạn',
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${p.sourceLabel} · ${formatDateForDisplay(p.occurredAt)}',
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        p.paidByMe ? '-$amount' : '+$amount',
        style: TextStyle(fontWeight: FontWeight.w700, color: p.paidByMe ? scheme.error : scheme.primary),
      ),
    );
  }
}
