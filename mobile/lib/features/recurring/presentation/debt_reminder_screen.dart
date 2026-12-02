import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/network_status.dart';
import '../data/recurring_service.dart';
import '../domain/debt_reminder_models.dart';
import '../../../core/widgets/snack_bar_now.dart';

/// Nhắc nợ cá nhân (spec 2026-11-13, Mục 4): người đang nợ mình, phân trang ở máy chủ, chọn rồi gửi.
/// Cờ "Đã nhắc hôm nay" chỉ để hiển thị — máy chủ mới là nơi chặn nhắc lặp và báo lại kết quả thật.
class DebtReminderScreen extends ConsumerStatefulWidget {
  const DebtReminderScreen({required this.groupId, required this.groupName, super.key});

  final String groupId;
  final String groupName;

  @override
  ConsumerState<DebtReminderScreen> createState() => _DebtReminderScreenState();
}

class _DebtReminderScreenState extends ConsumerState<DebtReminderScreen> {
  static const _pageSize = 20;
  static const _maxSelected = 100;

  int _page = 1;
  DebtorPage? _data;
  Object? _error;
  bool _loading = true;
  bool _sending = false;
  final _selected = <String>{};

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
      final data = await ref.read(recurringServiceProvider).listDebtors(widget.groupId, page: _page, limit: _pageSize);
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

  void _toggle(DebtorItem item, bool? checked) {
    if (checked == true && _selected.length >= _maxSelected) {
      ScaffoldMessenger.of(context).showSnackBarNow(
        const SnackBar(content: Text('Chọn tối đa $_maxSelected người — dùng "Nhắc tất cả" để nhắc hết')),
      );
      return;
    }
    setState(() {
      if (checked == true) {
        _selected.add(item.memberId);
      } else {
        _selected.remove(item.memberId);
      }
    });
  }

  Future<void> _send({required bool all}) async {
    if (all) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Nhắc nợ'),
          content: Text(
            'Nhắc tất cả ${_data?.total ?? 0} người đang nợ bạn? Ai đã được bạn nhắc hôm nay sẽ không bị nhắc lại.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Hủy')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Gửi nhắc nợ')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await ref
          .read(recurringServiceProvider)
          .remindDebtors(widget.groupId, memberIds: all ? null : _selected.toList(), all: all);
      messenger.showSnackBarNow(SnackBar(content: Text(remindResultMessage(result))));
      // Đã đóng màn trong lúc gửi: `_load` sẽ setState trên màn đã hủy — ném lỗi, biến thành công thành câu báo lỗi.
      if (!mounted) return;
      _selected.clear();
      await _load();
    } catch (e) {
      messenger.showSnackBarNow(SnackBar(content: Text(userMessage(e))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;
    final data = _data;
    final hasDebtors = data != null && data.total > 0;
    final canSend = !offline && !_sending && !_loading;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Nhắc nợ', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            Text('Nhóm ${widget.groupName}', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
      body: _body(data),
      bottomNavigationBar: hasDebtors
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (offline)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('Cần có mạng để nhắc nợ', style: TextStyle(color: scheme.error, fontSize: 12)),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: canSend ? () => _send(all: true) : null,
                            child: const Text('Nhắc tất cả'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: canSend && _selected.isNotEmpty ? () => _send(all: false) : null,
                            child: Text('Nhắc ${_selected.length} người đã chọn'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _body(DebtorPage? data) {
    if (_loading && data == null) return const Center(child: CircularProgressIndicator());
    if (_error != null && data == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(userMessage(_error!), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
          ],
        ),
      );
    }
    if (data == null || data.total == 0) {
      return const Center(child: Text('Không ai đang nợ bạn trong nhóm này'));
    }
    return Column(
      children: [
        if (_loading) const LinearProgressIndicator(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('${data.total} người đang nợ bạn', style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: data.items.length,
            itemBuilder: (context, i) {
              final item = data.items[i];
              return Opacity(
                opacity: item.remindedToday ? 0.45 : 1,
                child: CheckboxListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _selected.contains(item.memberId),
                  onChanged: item.remindedToday ? null : (checked) => _toggle(item, checked),
                  title: Text(item.displayName),
                  subtitle: item.remindedToday ? const Text('Đã nhắc hôm nay') : null,
                  secondary: Text(formatVndForDisplay(item.amount), style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              );
            },
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Trang trước',
              icon: const Icon(Icons.chevron_left),
              onPressed: !_loading && _page > 1 ? () => _goTo(_page - 1) : null,
            ),
            Text('Trang $_page / ${data.pageCount}'),
            IconButton(
              tooltip: 'Trang sau',
              icon: const Icon(Icons.chevron_right),
              onPressed: !_loading && _page < data.pageCount ? () => _goTo(_page + 1) : null,
            ),
          ],
        ),
      ],
    );
  }
}
