import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import '../../../domain/models/analytics_preferences.dart';
import '../../../domain/models/analytics_series.dart';
import '../../formatters/analytics_money_formatter.dart';
import '../theme/analytics_theme.dart';
import 'analytics_dot_plot_chart.dart';

/// Breakdown card displaying a dynamic title, primary formatted total, optional
/// inline secondary text (such as budget limit or goal target), optional
/// progress bar, and a rounded vertical bar chart powered by `fl_chart`.
class AnalyticsSingleBarChartCard extends StatelessWidget {
  /// Creates an [AnalyticsSingleBarChartCard].
  const AnalyticsSingleBarChartCard({
    super.key,
    required this.title,
    required this.primaryAmountText,
    required this.primaryAmountColor,
    required this.points,
    required this.hasData,
    required this.barColor,
    required this.highlightedBarColor,
    required this.emptyMessage,
    this.chartStyle = AnalyticsChartStyle.bar,
    this.secondaryAmountText,
    this.secondaryAmountColor,
    this.progressRatio,
    this.progressColor,
    this.valueLabelColor,
    this.highlightedValueLabelColor,
    this.highlightedAxisLabelColor,
    this.legend,
    this.onBarTapped,
  });

  /// Card heading (for example, selected stream, category, or goal name).
  final String title;

  /// Primary formatted monetary headline.
  final String primaryAmountText;

  /// Text color of [primaryAmountText].
  final Color primaryAmountColor;

  /// Optional secondary text rendered inline next to [primaryAmountText]
  /// (for example, `'Budget: LKR 70K'` or `'/ 1,500,000'`).
  final String? secondaryAmountText;

  /// Optional text color for [secondaryAmountText]; defaults to
  /// `colorScheme.onSurfaceVariant`.
  final Color? secondaryAmountColor;

  /// Optional progress value (`0.0..1.0`) rendered as a rounded bar above the
  /// vertical bars (used on Goal Savings Analytics).
  final double? progressRatio;

  /// Fill color of the optional progress bar.
  final Color? progressColor;

  /// Chronological bar chart points.
  final List<AnalyticsTimePoint> points;

  /// Whether at least one point has a non-zero value.
  final bool hasData;

  /// Visualization chart style chosen in Analytics Customization.
  final AnalyticsChartStyle chartStyle;

  /// Standard bar fill color.
  final Color barColor;

  /// Highlighted bar fill color (for example, peak spend, anomaly, or latest
  /// period).
  final Color highlightedBarColor;

  /// Label color above non-highlighted bars; defaults to [barColor].
  final Color? valueLabelColor;

  /// Optional label color above highlighted bars; defaults to
  /// [highlightedBarColor].
  final Color? highlightedValueLabelColor;

  /// Optional x-axis label color for highlighted bars.
  final Color? highlightedAxisLabelColor;

  /// Message rendered when [hasData] is `false`.
  final String emptyMessage;

  /// Optional compact legend widget rendered on the right of the card title.
  final Widget? legend;

  /// Optional callback invoked when the user taps a bar column (`bucketKey`).
  final ValueChanged<String>? onBarTapped;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final String? secondary = secondaryAmountText;
    final double? progress = progressRatio;

    return DecoratedBox(
      decoration: AnalyticsTheme.insetBoxDecoration,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      color: AnalyticsTheme.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (legend != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  legend!,
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                Text(
                  primaryAmountText,
                  style: TextStyle(
                    fontSize: 22,
                    color: primaryAmountColor,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                if (secondary != null && secondary.isNotEmpty)
                  Text(
                    secondary,
                    style: TextStyle(
                      fontSize: 12.5,
                      color:
                          secondaryAmountColor ?? AnalyticsTheme.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(999)),
                child: LinearProgressIndicator(
                  value: progress.clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: AnalyticsTheme.surfaceElevated,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    progressColor ?? AnalyticsTheme.primaryLime,
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            if (!hasData || points.isEmpty)
              _EmptyBarsPlaceholder(message: emptyMessage)
            else if (chartStyle == AnalyticsChartStyle.dotPlot)
              AnalyticsDotPlotChart.singleSeries(
                points: points,
                dotColor: barColor,
                highlightedDotColor: highlightedBarColor,
                seriesLabel: title,
                onPointTapped: onBarTapped,
              )
            else
              SizedBox(
                height: 162,
                width: double.infinity,
                child: switch (chartStyle) {
                  AnalyticsChartStyle.bar => _AnalyticsFlSingleBarChart(
                    points: points,
                    barColor: barColor,
                    highlightedBarColor: highlightedBarColor,
                    valueLabelColor: valueLabelColor ?? barColor,
                    highlightedValueLabelColor:
                        highlightedValueLabelColor ?? highlightedBarColor,
                    highlightedAxisLabelColor:
                        highlightedAxisLabelColor ?? highlightedBarColor,
                    onBarTapped: onBarTapped,
                  ),
                  AnalyticsChartStyle.line => _AnalyticsFlSingleLineChart(
                    points: points,
                    barColor: barColor,
                    highlightedBarColor: highlightedBarColor,
                    mutedColor: colorScheme.onSurfaceVariant,
                    onPointTapped: onBarTapped,
                  ),
                  AnalyticsChartStyle.dotPlot => const SizedBox.shrink(),
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _AnalyticsFlSingleBarChart extends StatelessWidget {
  const _AnalyticsFlSingleBarChart({
    required this.points,
    required this.barColor,
    required this.highlightedBarColor,
    required this.valueLabelColor,
    required this.highlightedValueLabelColor,
    required this.highlightedAxisLabelColor,
    this.onBarTapped,
  });

  final List<AnalyticsTimePoint> points;
  final Color barColor;
  final Color highlightedBarColor;
  final Color valueLabelColor;
  final Color highlightedValueLabelColor;
  final Color highlightedAxisLabelColor;
  final ValueChanged<String>? onBarTapped;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    int maxMinor = 0;
    for (final AnalyticsTimePoint p in points) {
      if (p.amountMinor > maxMinor) {
        maxMinor = p.amountMinor;
      }
    }
    final double rawMax = maxMinor > 0 ? maxMinor.toDouble() : 100.0;
    final double interval = _niceInterval(rawMax);
    final double niceTop = (rawMax / interval).ceilToDouble() * interval;
    final bool hasStackedBars = points.any(
      (AnalyticsTimePoint p) =>
          p.isHighlighted &&
          p.baseAmountMinor != null &&
          p.baseAmountMinor! > 0 &&
          p.baseAmountMinor! < p.amountMinor,
    );
    // Leave clean headroom above the tallest bar for its 1-line or 2-line label.
    final double maxY =
        math.max(niceTop, interval) * (hasStackedBars ? 1.36 : 1.24);

    final bool hasMultiLineAxis = points.any(
      (AnalyticsTimePoint p) => p.label.contains('\n'),
    );
    final Color gridColor = colorScheme.outlineVariant.withValues(alpha: 0.25);

    return BarChart(
      BarChartData(
        maxY: maxY,
        alignment: BarChartAlignment.spaceAround,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: interval,
          getDrawingHorizontalLine: (double value) => FlLine(
            color: value == 0 ? gridColor.withValues(alpha: 0.7) : gridColor,
            strokeWidth: 1,
            dashArray: value == 0 ? null : const <int>[3, 3],
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: hasMultiLineAxis ? 34 : 24,
              getTitlesWidget: (double value, TitleMeta meta) {
                final int index = value.round();
                if (index < 0 || index >= points.length) {
                  return const SizedBox.shrink();
                }
                final AnalyticsTimePoint point = points[index];
                final Widget labelWidget = FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    point.label,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      height: 1.15,
                      color: point.isHighlighted
                          ? highlightedAxisLabelColor
                          : colorScheme.onSurfaceVariant,
                      fontWeight: point.isHighlighted
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                );
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: onBarTapped == null
                      ? labelWidget
                      : GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onBarTapped!(point.bucketKey),
                          child: labelWidget,
                        ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          enabled: true,
          handleBuiltInTouches: false,
          allowTouchBarBackDraw: true,
          touchExtraThreshold: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 12,
          ),
          touchCallback:
              (FlTouchEvent event, BarTouchResponse? barTouchResponse) {
                if (onBarTapped == null) {
                  return;
                }
                if (event is FlTapUpEvent) {
                  final int? groupIndex =
                      barTouchResponse?.spot?.touchedBarGroupIndex;
                  if (groupIndex != null &&
                      groupIndex >= 0 &&
                      groupIndex < points.length) {
                    onBarTapped!(points[groupIndex].bucketKey);
                  }
                }
              },
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (BarChartGroupData group) => Colors.transparent,
            tooltipPadding: EdgeInsets.zero,
            tooltipMargin: 4,
            getTooltipItem:
                (
                  BarChartGroupData group,
                  int groupIndex,
                  BarChartRodData rod,
                  int rodIndex,
                ) {
                  if (groupIndex < 0 || groupIndex >= points.length) {
                    return null;
                  }
                  final AnalyticsTimePoint point = points[groupIndex];
                  if (point.amountMinor <= 0) {
                    return null;
                  }
                  final int? baseMinor = point.baseAmountMinor;
                  final bool isStacked =
                      point.isHighlighted &&
                      baseMinor != null &&
                      baseMinor > 0 &&
                      baseMinor < point.amountMinor;
                  String formatVal(int minor) => minor >= 100000000
                      ? AnalyticsMoneyFormatter.formatCompact(minor)
                      : AnalyticsMoneyFormatter.formatAmount(minor);
                  final TextStyle baseStyle =
                      textTheme.labelSmall ?? const TextStyle();
                  if (isStacked) {
                    return BarTooltipItem(
                      '+${formatVal(point.highlightedAmountMinor)}\n',
                      baseStyle.copyWith(
                        fontSize: 9.2,
                        height: 1.15,
                        color: highlightedValueLabelColor,
                        fontWeight: FontWeight.w700,
                      ),
                      children: <TextSpan>[
                        TextSpan(
                          text: formatVal(baseMinor),
                          style: baseStyle.copyWith(
                            fontSize: 8.4,
                            height: 1.15,
                            color: valueLabelColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    );
                  }
                  return BarTooltipItem(
                    formatVal(point.amountMinor),
                    baseStyle.copyWith(
                      fontSize: 9.5,
                      color: point.isHighlighted
                          ? highlightedValueLabelColor
                          : valueLabelColor,
                      fontWeight: FontWeight.w700,
                    ),
                  );
                },
          ),
        ),
        barGroups: <BarChartGroupData>[
          for (int i = 0; i < points.length; i++)
            () {
              final AnalyticsTimePoint point = points[i];
              final int? baseMinor = point.baseAmountMinor;
              final bool isStacked =
                  point.isHighlighted &&
                  baseMinor != null &&
                  baseMinor > 0 &&
                  baseMinor < point.amountMinor;
              final double totalY = point.amountMinor.toDouble();
              // Ensure small unusual caps (e.g. +360 on a 12,500 bill) remain
              // visually distinct above the gray normal base while preserving
              // exact proportions whenever the unusual cap is >= 6% of scale.
              final double visualSplitY = isStacked
                  ? math.min(
                      baseMinor.toDouble(),
                      math.max(0.0, totalY - (niceTop * 0.06)),
                    )
                  : totalY;
              return BarChartGroupData(
                x: i,
                showingTooltipIndicators: point.amountMinor > 0
                    ? const <int>[0]
                    : const <int>[],
                barRods: <BarChartRodData>[
                  BarChartRodData(
                    toY: totalY,
                    width: 22,
                    color: isStacked
                        ? Colors.transparent
                        : (point.isHighlighted
                              ? highlightedBarColor
                              : barColor),
                    rodStackItems: isStacked
                        ? <BarChartRodStackItem>[
                            BarChartRodStackItem(0, visualSplitY, barColor),
                            BarChartRodStackItem(
                              visualSplitY,
                              totalY,
                              highlightedBarColor,
                            ),
                          ]
                        : const <BarChartRodStackItem>[],
                    borderRadius: const BorderRadius.all(Radius.circular(6)),
                    backDrawRodData: BackgroundBarChartRodData(
                      show: true,
                      toY: niceTop,
                      color: colorScheme.onSurface.withValues(alpha: 0.04),
                    ),
                  ),
                ],
              );
            }(),
        ],
      ),
      duration: const Duration(milliseconds: 250),
    );
  }

  static double _niceInterval(double maxVal) {
    final double rough = maxVal / 3.0;
    if (rough <= 0) {
      return 100.0;
    }
    final double magnitude = math
        .pow(10, (math.log(rough) / math.ln10).floor())
        .toDouble();
    final double normalized = rough / magnitude;
    final double niceMultiplier;
    if (normalized <= 1.0) {
      niceMultiplier = 1.0;
    } else if (normalized <= 2.0) {
      niceMultiplier = 2.0;
    } else if (normalized <= 5.0) {
      niceMultiplier = 5.0;
    } else {
      niceMultiplier = 10.0;
    }
    return niceMultiplier * magnitude;
  }
}

class _EmptyBarsPlaceholder extends StatelessWidget {
  const _EmptyBarsPlaceholder({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return SizedBox(
      height: 112,
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _AnalyticsFlSingleLineChart extends StatelessWidget {
  const _AnalyticsFlSingleLineChart({
    required this.points,
    required this.barColor,
    required this.highlightedBarColor,
    required this.mutedColor,
    this.onPointTapped,
  });

  final List<AnalyticsTimePoint> points;
  final Color barColor;
  final Color highlightedBarColor;
  final Color mutedColor;
  final ValueChanged<String>? onPointTapped;

  @override
  Widget build(BuildContext context) {
    int maxMinor = 0;
    for (final AnalyticsTimePoint p in points) {
      if (p.amountMinor > maxMinor) {
        maxMinor = p.amountMinor;
      }
    }
    final double maxY = maxMinor > 0 ? maxMinor * 1.18 : 100.0;
    final bool hasAnyHighlighted = points.any(
      (AnalyticsTimePoint p) => p.isHighlighted,
    );
    final Color lineColor = hasAnyHighlighted ? highlightedBarColor : barColor;

    return LineChart(
      LineChartData(
        minY: 0,
        maxY: maxY,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: mutedColor.withValues(alpha: 0.16), strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          handleBuiltInTouches: true,
          touchCallback:
              (FlTouchEvent event, LineTouchResponse? touchResponse) {
                if (onPointTapped == null) {
                  return;
                }
                if (event is FlTapUpEvent &&
                    touchResponse?.lineBarSpots != null &&
                    touchResponse!.lineBarSpots!.isNotEmpty) {
                  final int idx = touchResponse.lineBarSpots!.first.x
                      .round()
                      .clamp(0, points.length - 1);
                  onPointTapped!(points[idx].bucketKey);
                }
              },
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AnalyticsTheme.surface,
            tooltipBorder: BorderSide(color: AnalyticsTheme.borderControl),
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipItems: (List<LineBarSpot> touchedSpots) {
              return touchedSpots.map((LineBarSpot spot) {
                final int idx = spot.x.round().clamp(0, points.length - 1);
                final AnalyticsTimePoint p = points[idx];
                final String period = p.label.replaceAll('\n', ' ');
                final int? baseMinor = p.baseAmountMinor;
                final bool isStacked =
                    p.isHighlighted &&
                    baseMinor != null &&
                    baseMinor > 0 &&
                    baseMinor < p.amountMinor;
                final String valueLabel = isStacked
                    ? '+${AnalyticsMoneyFormatter.formatAmount(p.highlightedAmountMinor)} '
                          '(Normal: ${AnalyticsMoneyFormatter.formatAmount(baseMinor)})'
                    : AnalyticsMoneyFormatter.formatAmount(p.amountMinor);
                return LineTooltipItem(
                  '$period · $valueLabel',
                  TextStyle(
                    color: p.isHighlighted
                        ? highlightedBarColor
                        : AnalyticsTheme.textPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFeatures: AnalyticsTheme.tabularFigures,
                  ),
                );
              }).toList();
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: 1,
              getTitlesWidget: (double value, TitleMeta meta) {
                final int idx = value.round();
                if (idx < 0 || idx >= points.length) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  space: 5,
                  child: Text(
                    points[idx].label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10,
                      color: points[idx].isHighlighted
                          ? highlightedBarColor
                          : mutedColor,
                      fontWeight: points[idx].isHighlighted
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: <LineChartBarData>[
          LineChartBarData(
            spots: [
              for (int i = 0; i < points.length; i++)
                FlSpot(i.toDouble(), points[i].amountMinor.toDouble()),
            ],
            isCurved: true,
            curveSmoothness: 0.22,
            preventCurveOverShooting: true,
            preventCurveOvershootingThreshold: 0,
            color: lineColor,
            barWidth: 2.5,
            dotData: FlDotData(
              show: true,
              getDotPainter:
                  (FlSpot spot, double _, LineChartBarData _, int i) {
                    final bool isHighlighted =
                        i >= 0 && i < points.length && points[i].isHighlighted;
                    final Color dotColor = isHighlighted
                        ? highlightedBarColor
                        : barColor;
                    return FlDotCirclePainter(
                      radius: isHighlighted ? 4.2 : 3.2,
                      color: dotColor,
                      strokeWidth: 1.5,
                      strokeColor: AnalyticsTheme.canvas,
                    );
                  },
            ),
            belowBarData: BarAreaData(
              show: true,
              color: lineColor.withValues(alpha: 0.14),
            ),
          ),
        ],
      ),
    );
  }
}
