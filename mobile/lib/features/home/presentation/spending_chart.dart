import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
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

/// Bảng màu phân loại 8 màu đã kiểm định mù màu (skill dataviz, references/palette.md),
/// dùng theo thứ tự cố định cho lát biểu đồ tròn; nền tối dùng bộ bước riêng.
const _seriesLight = [
  Color(0xFF257DE0), Color(0xFFF47230), Color(0xFF00B894), Color(0xFFF2A600),
  Color(0xFFEE7FAC), Color(0xFF008A17), Color(0xFF6A4CE2), Color(0xFFEC4647),
];
const _seriesDark = [
  Color(0xFF338CED), Color(0xFFE76624), Color(0xFF00A888), Color(0xFFD28E05),
  Color(0xFFE24D8B), Color(0xFF0AAC23), Color(0xFF9887EF), Color(0xFFEB6263),
];

const _styleIcons = {
  SpendingChartStyle.column: Icons.bar_chart_rounded,
  SpendingChartStyle.bar: Icons.align_horizontal_left_rounded,
  SpendingChartStyle.pie: Icons.pie_chart_rounded,
};

/// Thống kê chi tiêu trên Home: người dùng chọn dữ liệu ([SpendingChartKind]) và kiểu vẽ
/// ([SpendingChartStyle]) trong hai dropdown, cộng kỳ Tuần/Tháng/Năm.
/// "Phần của bạn" = phần chia cho tôi trong các khoản chi (khoản có tên tôi), không phải số tôi đứng ra trả.
/// Tính từ kho trên máy nên đổi ngay khi thêm/sửa chi.
class SpendingChart extends ConsumerStatefulWidget {
  const SpendingChart({super.key});

  @override
  ConsumerState<SpendingChart> createState() => _SpendingChartState();
}

class _SpendingChartState extends ConsumerState<SpendingChart> {
  SpendingChartKind _kind = SpendingChartKind.mine;
  SpendingChartStyle _style = SpendingChartStyle.column;
  SpendingPeriod _period = SpendingPeriod.week;

  static const _maxBarHeight = 100.0;

  /// Dữ liệu + kiểu biểu đồ chọn gần nhất thành mặc định — lưu trong kho trên máy (cùng hộp với lựa
  /// chọn ẩn số tiền), không gửi lên máy chủ.
  static const _savedKey = 'homeChart';

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    try {
      final saved = await ref.read(localStoreProvider).get(Boxes.uiPrefs, _savedKey);
      final kind = SpendingChartKind.values.asNameMap()[saved?['kind']];
      final style = SpendingChartStyle.values.asNameMap()[saved?['style']];
      if (!mounted) return;
      setState(() {
        _kind = kind ?? _kind;
        _style = style ?? _style;
      });
    } catch (e) {
      // Đọc không được thì dùng lựa chọn mặc định.
      AppLogger.warning('Không đọc được biểu đồ đã chọn: $e', context: 'SpendingChart');
    }
  }

  Future<void> _select({SpendingChartKind? kind, SpendingChartStyle? style}) async {
    setState(() {
      _kind = kind ?? _kind;
      _style = style ?? _style;
    });
    try {
      await ref.read(localStoreProvider).putAll(Boxes.uiPrefs, {
        _savedKey: {'kind': _kind.name, 'style': _style.name},
      });
    } catch (e) {
      // Không lưu được chỉ làm mất lựa chọn ở lần mở sau — màn hình vẫn đổi ngay.
      AppLogger.warning('Không lưu được biểu đồ đã chọn: $e', context: 'SpendingChart');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hidden = ref.watch(amountsHiddenProvider);
    final userId = ref.watch(userProfileNotifierProvider).value?.id;
    final groups = ref.watch(myGroupsProvider).value ?? const [];
    final finances = [for (final g in groups) (g.name, ref.watch(groupFinanceProvider(g.id)).value)];
    final shares = [for (final (_, f) in finances) ...?f?.sharesOfUser(userId)];
    final now = DateTime.now();
    String money(BigInt v) => maskAmount(formatVndForDisplay(v.toString()), hidden: hidden);
    BigInt sum(List<SpendingBar> bars) => bars.fold(BigInt.zero, (s, b) => s + b.amount);

    // Mọi lựa chọn dữ liệu quy về một danh sách (nhãn, số tiền) để vẽ được bằng cả ba kiểu.
    final (String caption, String headline, List<SpendingBar> bars, String? note) = switch (_kind) {
      SpendingChartKind.mine => () {
          final bars = spendingBars(shares, _period, now);
          return ('phần được chia cho bạn', money(sum(bars)), bars, null);
        }(),
      SpendingChartKind.group => () {
          final bars = groupBars(
              [for (final (name, f) in finances) (name, f?.sharesOfUser(userId) ?? const [])], _period, now);
          return ('phần của bạn theo từng nhóm', money(sum(bars)), bars, null);
        }(),
      SpendingChartKind.paidVsShare => () {
          final paid = periodTotal([for (final (_, f) in finances) ...?f?.paymentsOfUser(userId)], _period, now);
          final share = periodTotal(shares, _period, now);
          final diff = paid - share;
          return (
            'chênh lệch đã trả − phần của bạn',
            maskAmount(formatVndSigned(diff.toString()), hidden: hidden),
            [SpendingBar('Bạn đã trả', paid), SpendingBar('Phần của bạn', share)],
            diff == BigInt.zero
                ? 'Bạn trả đúng bằng phần của mình.'
                : diff > BigInt.zero
                    ? 'Bạn trả hộ người khác nhiều hơn phần của mình.'
                    : 'Người khác trả hộ bạn nhiều hơn.',
          );
        }(),
    };

    final chart = sum(bars) == BigInt.zero && _style != SpendingChartStyle.column
        ? _empty(context)
        : switch (_style) {
            SpendingChartStyle.column => _columns(context, bars, hidden: hidden),
            SpendingChartStyle.bar => _hBars(context, bars, hidden: hidden),
            SpendingChartStyle.pie => _pie(context, pieSlices(bars), hidden: hidden),
          };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Thống kê chi tiêu',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: colorScheme.onSurface)),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: cardDecoration(colorScheme, radius: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: _kindDropdown(context)),
                    const SizedBox(width: 8),
                    _styleMenu(context),
                  ],
                ),
                const SizedBox(height: 12),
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
                if (note != null) ...[
                  const SizedBox(height: 12),
                  Text(note, style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _outlined(ColorScheme colorScheme) => BoxDecoration(
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      );

  /// Dropdown chọn dữ liệu thống kê.
  Widget _kindDropdown(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: _outlined(colorScheme),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<SpendingChartKind>(
          value: _kind,
          isExpanded: true,
          borderRadius: BorderRadius.circular(12),
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colorScheme.onSurface),
          items: [
            for (final k in SpendingChartKind.values)
              DropdownMenuItem(value: k, child: Text(k.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (k) => _select(kind: k),
        ),
      ),
    );
  }

  /// Nút chọn kiểu biểu đồ: chỉ hiện icon cho gọn trên màn hẹp; menu mở ra có cả chữ
  /// (PopupMenu tự đo bề rộng theo nội dung, không bị bó theo nút như DropdownButton).
  Widget _styleMenu(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return PopupMenuButton<SpendingChartStyle>(
      tooltip: 'Kiểu biểu đồ: ${_style.label}',
      initialValue: _style,
      onSelected: (s) => _select(style: s),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      itemBuilder: (_) => [
        for (final s in SpendingChartStyle.values)
          PopupMenuItem(
            value: s,
            child: Row(
              children: [Icon(_styleIcons[s], size: 20), const SizedBox(width: 10), Text(s.label)],
            ),
          ),
      ],
      child: Container(
        height: 48,
        padding: const EdgeInsets.only(left: 12, right: 6),
        decoration: _outlined(colorScheme),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_styleIcons[_style], size: 20, color: colorScheme.onSurface),
            Icon(Icons.arrow_drop_down, color: colorScheme.onSurfaceVariant),
          ],
        ),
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

  /// Cột chứa hôm nay tô đậm; dữ liệu không theo thời gian (không cột nào là "hiện tại") tô đậm hết.
  Color _barColor(BuildContext context, SpendingBar bar, {required bool anyCurrent}) =>
      BrandColors.of(context).fill.withValues(alpha: !anyCurrent || bar.current ? 1 : 0.45);

  /// Thanh ngang: nhãn + số tiền ở trên, độ dài tỉ lệ với cột lớn nhất.
  Widget _hBars(BuildContext context, List<SpendingBar> bars, {required bool hidden}) {
    final colorScheme = Theme.of(context).colorScheme;
    final peak = bars.fold(BigInt.zero, (m, b) => b.amount > m ? b.amount : m);
    final anyCurrent = bars.any((b) => b.current);
    return Column(
      children: [
        for (final bar in bars)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(bar.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: colorScheme.onSurface)),
                    ),
                    Text(
                      maskAmount(formatVndForDisplay(bar.amount.toString()), hidden: hidden),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colorScheme.onSurface),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: peak == BigInt.zero ? 0 : bar.amount.toDouble() / peak.toDouble(),
                    minHeight: 10,
                    color: _barColor(context, bar, anyCurrent: anyCurrent),
                    backgroundColor: colorScheme.surfaceContainerHighest,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// Biểu đồ cột dọc.
  Widget _columns(BuildContext context, List<SpendingBar> bars, {required bool hidden}) {
    final colorScheme = Theme.of(context).colorScheme;
    final peak = bars.fold(BigInt.zero, (m, b) => b.amount > m ? b.amount : m);
    final anyCurrent = bars.any((b) => b.current);
    if (bars.isEmpty) return _empty(context);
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
                          : _barColor(context, bar, anyCurrent: anyCurrent),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    bar.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: bar.current ? FontWeight.w700 : FontWeight.w400,
                      color: bar.current ? colorScheme.onSurface : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Biểu đồ tròn (vành khuyên) + chú giải: màu, nhãn, số tiền, phần trăm.
  // ponytail: màu theo thứ tự lát (lớn trước) chứ không cố định theo từng nhóm — đổi kỳ có thể đổi màu
  // của một nhóm; gán màu theo nhóm khi cần so sánh giữa các kỳ.
  Widget _pie(BuildContext context, List<SpendingBar> slices, {required bool hidden}) {
    final colorScheme = Theme.of(context).colorScheme;
    final palette = Theme.of(context).brightness == Brightness.dark ? _seriesDark : _seriesLight;
    final total = slices.fold(BigInt.zero, (s, b) => s + b.amount);
    return Column(
      children: [
        SizedBox(
          height: 160,
          width: 160,
          child: CustomPaint(
            painter: _DonutPainter(
              [for (final s in slices) s.amount.toDouble() / total.toDouble()],
              palette,
              gapColor: cardColor(colorScheme),
            ),
          ),
        ),
        const SizedBox(height: 16),
        for (final (i, s) in slices.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: palette[i], shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(s.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: colorScheme.onSurface)),
                ),
                Text(
                  maskAmount(formatVndForDisplay(s.amount.toString()), hidden: hidden),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colorScheme.onSurface),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    '${(s.amount * BigInt.from(100) / total).round()}%',
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Vành khuyên: mỗi lát một màu theo thứ tự bảng màu, khe 2px màu nền giữa các lát.
class _DonutPainter extends CustomPainter {
  _DonutPainter(this.fractions, this.palette, {required this.gapColor});

  final List<double> fractions;
  final List<Color> palette;
  final Color gapColor;

  @override
  void paint(Canvas canvas, Size size) {
    const thickness = 28.0;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - thickness / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness;
    var start = -math.pi / 2;
    for (final (i, f) in fractions.indexed) {
      final sweep = f * 2 * math.pi;
      canvas.drawArc(rect, start, sweep, false, arc..color = palette[i]);
      start += sweep;
    }
    if (fractions.length < 2) return;
    // Khe giữa các lát: kẻ đường màu nền dọc theo bán kính tại mỗi ranh giới.
    final gap = Paint()
      ..color = gapColor
      ..strokeWidth = 2;
    start = -math.pi / 2;
    for (final f in fractions) {
      final dir = Offset(math.cos(start), math.sin(start));
      canvas.drawLine(center + dir * (radius - thickness / 2), center + dir * (radius + thickness / 2), gap);
      start += f * 2 * math.pi;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.gapColor != gapColor || old.palette != palette || !listEquals(old.fractions, fractions);
}
