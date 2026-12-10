import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/formatters.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/storage/local_store.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../../core/theme/app_theme.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../domain/spending_stats.dart';

/// Thống kê chi tiêu trên Home — người dùng chọn một biểu đồ ([SpendingChartKind]) và một kỳ.
/// "Phần của bạn" = phần chia cho tôi trong các khoản chi (khoản có tên tôi), không phải số tôi đứng ra trả.
/// Tính từ kho trên máy nên đổi ngay khi thêm/sửa chi.
class SpendingChart extends ConsumerStatefulWidget {
  const SpendingChart({super.key});

  @override
  ConsumerState<SpendingChart> createState() => _SpendingChartState();
}

class _SpendingChartState extends ConsumerState<SpendingChart> {
  SpendingChartKind _kind = SpendingChartKind.time;
  SpendingPeriod _period = SpendingPeriod.week;

  static const _maxBarHeight = 100.0;

  /// Biểu đồ bấm chọn gần nhất thành mặc định — lưu trong kho trên máy (cùng hộp với lựa chọn ẩn số tiền),
  /// không gửi lên máy chủ.
  static const _savedKey = 'homeChart';

  @override
  void initState() {
    super.initState();
    _loadSavedKind();
  }

  Future<void> _loadSavedKind() async {
    try {
      final saved = await ref.read(localStoreProvider).get(Boxes.uiPrefs, _savedKey);
      final kind = SpendingChartKind.values.asNameMap()[saved?['kind']];
      if (kind != null && mounted) setState(() => _kind = kind);
    } catch (e) {
      // Đọc không được thì dùng biểu đồ mặc định.
      AppLogger.warning('Không đọc được biểu đồ đã chọn: $e', context: 'SpendingChart');
    }
  }

  Future<void> _selectKind(SpendingChartKind kind) async {
    setState(() => _kind = kind);
    try {
      await ref.read(localStoreProvider).putAll(Boxes.uiPrefs, {
        _savedKey: {'kind': kind.name},
      });
    } catch (e) {
      // Không lưu được chỉ làm mất lựa chọn ở lần mở sau — màn hình vẫn đổi ngay.
      AppLogger.warning('Không lưu được biểu đồ đã chọn: $e', context: 'SpendingChart');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final brand = BrandColors.of(context);
    final hidden = ref.watch(amountsHiddenProvider);
    final userId = ref.watch(userProfileNotifierProvider).value?.id;
    final groups = ref.watch(myGroupsProvider).value ?? const [];
    final finances = [for (final g in groups) (g.name, ref.watch(groupFinanceProvider(g.id)).value)];
    final shares = [for (final (_, f) in finances) ...?f?.sharesOfUser(userId)];
    final now = DateTime.now();
    String money(BigInt v) => maskAmount(formatVndForDisplay(v.toString()), hidden: hidden);

    final (String caption, String headline, Widget chart) = switch (_kind) {
      SpendingChartKind.time => () {
          final bars = spendingBars(shares, _period, now);
          return (
            'phần được chia cho bạn',
            money(bars.fold(BigInt.zero, (sum, b) => sum + b.amount)),
            _columns(context, bars, hidden: hidden),
          );
        }(),
      SpendingChartKind.group => () {
          final bars = groupBars([for (final (name, f) in finances) (name, f?.sharesOfUser(userId) ?? const [])],
              _period, now);
          final total = bars.fold(BigInt.zero, (sum, b) => sum + b.amount);
          return (
            'phần của bạn theo từng nhóm',
            money(total),
            bars.isEmpty
                ? _empty(context)
                : Column(
                    children: [
                      for (final b in bars)
                        _hBar(
                          context,
                          '${b.label} · ${(b.amount * BigInt.from(100) ~/ total)}%',
                          b.amount,
                          bars.first.amount,
                          hidden: hidden,
                          color: brand.fill,
                        ),
                    ],
                  ),
          );
        }(),
      SpendingChartKind.paidVsShare => () {
          final paid = periodTotal([for (final (_, f) in finances) ...?f?.paymentsOfUser(userId)], _period, now);
          final share = periodTotal(shares, _period, now);
          final peak = paid > share ? paid : share;
          final diff = paid - share;
          return (
            'chênh lệch đã trả − phần của bạn',
            maskAmount(formatVndSigned(diff.toString()), hidden: hidden),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _hBar(context, 'Bạn đã trả', paid, peak, hidden: hidden, color: brand.fill),
                _hBar(context, 'Phần của bạn', share, peak,
                    hidden: hidden, color: brand.fill.withValues(alpha: 0.45)),
                Text(
                  diff == BigInt.zero
                      ? 'Bạn trả đúng bằng phần của mình.'
                      : diff > BigInt.zero
                          ? 'Bạn trả hộ người khác nhiều hơn phần của mình.'
                          : 'Người khác trả hộ bạn nhiều hơn.',
                  style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          );
        }(),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Thống kê chi tiêu',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: colorScheme.onSurface)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in SpendingChartKind.values)
                ChoiceChip(
                  label: Text(k.label),
                  selected: k == _kind,
                  showCheckmark: false,
                  onSelected: (_) => _selectKind(k),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: cardDecoration(colorScheme, radius: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<SpendingPeriod>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(visualDensity: VisualDensity.compact),
                    segments: [
                      for (final p in SpendingPeriod.values) ButtonSegment(value: p, label: Text(p.label)),
                    ],
                    selected: {_period},
                    onSelectionChanged: (s) => setState(() => _period = s.first),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '${_period.caption} · $caption',
                  style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
                Text(
                  headline,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: colorScheme.onSurface),
                ),
                const SizedBox(height: 16),
                chart,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Chưa có khoản chi nào trong kỳ này',
          style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );

  /// Thanh ngang: nhãn + số tiền ở trên, độ dài tỉ lệ với [peak].
  Widget _hBar(
    BuildContext context,
    String label,
    BigInt amount,
    BigInt peak, {
    required bool hidden,
    required Color color,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: colorScheme.onSurface)),
              ),
              Text(
                maskAmount(formatVndForDisplay(amount.toString()), hidden: hidden),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colorScheme.onSurface),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: peak == BigInt.zero ? 0 : amount.toDouble() / peak.toDouble(),
              minHeight: 10,
              color: color,
              backgroundColor: colorScheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }

  /// Biểu đồ cột theo thời gian; cột chứa hôm nay tô đậm.
  Widget _columns(BuildContext context, List<SpendingBar> bars, {required bool hidden}) {
    final colorScheme = Theme.of(context).colorScheme;
    final brand = BrandColors.of(context);
    final peak = bars.fold(BigInt.zero, (m, b) => b.amount > m ? b.amount : m);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final bar in bars)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 14,
                    child: hidden || bar.amount == BigInt.zero
                        ? null
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              formatVndCompact(bar.amount.toString()),
                              style: TextStyle(fontSize: 10, color: colorScheme.onSurfaceVariant),
                            ),
                          ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    // Cột 0 đ vẫn để một vạch mỏng làm trục.
                    height: peak == BigInt.zero
                        ? 3
                        : (bar.amount.toDouble() / peak.toDouble() * _maxBarHeight).clamp(3, _maxBarHeight),
                    decoration: BoxDecoration(
                      color: bar.amount == BigInt.zero
                          ? colorScheme.surfaceContainerHighest
                          : brand.fill.withValues(alpha: bar.current ? 1 : 0.45),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      bar.label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: bar.current ? FontWeight.w700 : FontWeight.w400,
                        color: bar.current ? colorScheme.onSurface : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
