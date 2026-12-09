import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../../core/theme/app_theme.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../domain/spending_stats.dart';

/// Biểu đồ "Bạn đã chi": cộng phần chia cho tôi trong các khoản chi của mọi nhóm (khoản có tên tôi),
/// không phải số tiền tôi đứng ra trả. Tính từ kho trên máy nên đổi ngay khi thêm/sửa chi.
class SpendingChart extends ConsumerStatefulWidget {
  const SpendingChart({super.key});

  @override
  ConsumerState<SpendingChart> createState() => _SpendingChartState();
}

class _SpendingChartState extends ConsumerState<SpendingChart> {
  SpendingPeriod _period = SpendingPeriod.week;

  static const _maxBarHeight = 100.0;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final brand = BrandColors.of(context);
    final hidden = ref.watch(amountsHiddenProvider);
    final userId = ref.watch(userProfileNotifierProvider).value?.id;
    final groups = ref.watch(myGroupsProvider).value ?? const [];
    final shares = [
      for (final g in groups) ...?ref.watch(groupFinanceProvider(g.id)).value?.sharesOfUser(userId),
    ];
    final bars = spendingBars(shares, _period, DateTime.now());
    final total = bars.fold(BigInt.zero, (sum, b) => sum + b.amount);
    final peak = bars.fold(BigInt.zero, (m, b) => b.amount > m ? b.amount : m);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Bạn đã chi', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: colorScheme.onSurface)),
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
                  '${_period.caption} · phần được chia cho bạn',
                  style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
                Text(
                  maskAmount(formatVndForDisplay(total.toString()), hidden: hidden),
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: colorScheme.onSurface),
                ),
                const SizedBox(height: 16),
                Row(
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
