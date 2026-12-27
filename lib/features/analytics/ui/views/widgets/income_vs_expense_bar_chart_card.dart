import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import '../../../domain/models/analytics_preferences.dart';
import '../../../domain/models/analytics_series.dart';
import '../../formatters/analytics_money_formatter.dart';
import '../theme/analytics_theme.dart';
import 'analytics_dot_plot_chart.dart';

/// Grouped Income vs Expenses vertical bar chart card powered by `fl_chart`,
/// displayed on the Financial Analytics Dashboard.
class IncomeVsExpenseBarChartCard extends StatelessWidget {
  /// Creates an [IncomeVsExpenseBarChartCard].
  const IncomeVsExpenseBarChartCard({
    super.key,
    required this.series,
    required this.hasData,
    required this.onBucketSelected,
    this.chartStyle = AnalyticsChartStyle.bar,
    this.rangeLabel = '',
    this.emptyMessage = 'No income or expense activity in this period yet.',
  });

  /// Chronological paired income and expense totals.
  final List<IncomeExpensePairPoint> series;

  /// Whether at least one non-zero bar exists in [series].
  final bool hasData;

  /// Visualization chart style chosen by the user (`bar`, `line`, or
  /// `dotPlot`).
  final AnalyticsChartStyle chartStyle;

  /// Dynamic date range suffix appended to the chart title (for example,
  /// `'May – Oct'`).
  final String rangeLabel;

  /// Message rendered when [hasData] is `false`.
  final String emptyMessage;

  /// Callback invoked when the user taps a period bucket column.
  final ValueChanged<String> onBucketSelected;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String heading = rangeLabel.isEmpty
        ? 'Income vs Expenses'
        : 'Income vs Expenses ($rangeLabel)';

    return DecoratedBox(
      decoration: AnalyticsTheme.insetBoxDecoration,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    heading,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      color: AnalyticsTheme.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                _LegendDot(color: AnalyticsTheme.primaryLime, label: 'In'),
                const SizedBox(width: 10),
                _LegendDot(color: AnalyticsTheme.expenseRed, label: 'Ex'),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (!hasData || series.isEmpty)
              _ChartEmptyPlaceholder(message: emptyMessage)
            else if (chartStyle == AnalyticsChartStyle.dotPlot)
              AnalyticsDotPlotChart.incomeVsExpense(
                series: series,
                onBucketSelected: onBucketSelected,
              )
            else
              SizedBox(
                height: 162,
                width: double.infinity,
                child: switch (chartStyle) {
                  AnalyticsChartStyle.bar => _IncomeExpenseFlBarChart(
                    series: series,
                    onBucketSelected: onBucketSelected,
                  ),
                  AnalyticsChartStyle.line => _IncomeExpenseFlLineChart(
                    series: series,
                    onBucketSelected: onBucketSelected,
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

class _IncomeExpenseFlBarChart extends StatelessWidget {
  const _IncomeExpenseFlBarChart({
    required this.series,
    required this.onBucketSelected,
  });

  final List<IncomeExpensePairPoint> series;
  final ValueChanged<String> onBucketSelected;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    int maxMinor = 0;
    for (final IncomeExpensePairPoint point in series) {
      maxMinor = math.max(
        maxMinor,
        math.max(point.incomeMinor, point.expenseMinor),
      );
    }
    final double rawMax = maxMinor > 0 ? maxMinor.toDouble() : 100.0;
    final double interval = _niceInterval(rawMax);
    final double maxY = math.max(
      (rawMax / interval).ceilToDouble() * interval,
      interval,
    );

    final bool hasMultiLineAxis = series.any(
      (IncomeExpensePairPoint p) => p.label.contains('\n'),
    );
    final Color gridColor = AnalyticsTheme.dividerHairline;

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
                if (index < 0 || index >= series.length) {
                  return const SizedBox.shrink();
                }
                final IncomeExpensePairPoint point = series[index];
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onBucketSelected(point.bucketKey),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        point.label,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        style: textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          height: 1.15,
                          color: point.isHighlighted
                              ? AnalyticsTheme.primaryLime
                              : AnalyticsTheme.textSecondary,
                          fontWeight: point.isHighlighted
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          enabled: true,
          handleBuiltInTouches: true,
          touchExtraThreshold: const EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 10,
          ),
          touchCallback:
              (FlTouchEvent event, BarTouchResponse? barTouchResponse) {
                if (event is FlTapUpEvent) {
                  final int? groupIndex =
                      barTouchResponse?.spot?.touchedBarGroupIndex;
                  if (groupIndex != null &&
                      groupIndex >= 0 &&
                      groupIndex < series.length) {
                    onBucketSelected(series[groupIndex].bucketKey);
                  }
                }
              },
          touchTooltipData: BarTouchTooltipData(
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            tooltipBorderRadius: const BorderRadius.all(Radius.circular(10)),
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            getTooltipColor: (BarChartGroupData group) => AnalyticsTheme.canvas,
            getTooltipItem:
                (
                  BarChartGroupData group,
                  int groupIndex,
                  BarChartRodData rod,
                  int rodIndex,
                ) {
                  if (groupIndex < 0 || groupIndex >= series.length) {
                    return null;
                  }
                  final IncomeExpensePairPoint point = series[groupIndex];
                  final String kind = rodIndex == 0 ? 'In' : 'Ex';
                  final int minor = rodIndex == 0
                      ? point.incomeMinor
                      : point.expenseMinor;
                  final Color color = rodIndex == 0
                      ? AnalyticsTheme.primaryLime
                      : AnalyticsTheme.expenseRed;
                  return BarTooltipItem(
                    '$kind: ${AnalyticsMoneyFormatter.formatAmount(minor)}',
                    (textTheme.labelSmall ?? const TextStyle()).copyWith(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  );
                },
          ),
        ),
        barGroups: <BarChartGroupData>[
          for (int i = 0; i < series.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 3,
              barRods: <BarChartRodData>[
                BarChartRodData(
                  toY: series[i].incomeMinor.toDouble(),
                  width: 11,
                  color: AnalyticsTheme.primaryLime,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
                BarChartRodData(
                  toY: series[i].expenseMinor.toDouble(),
                  width: 11,
                  color: AnalyticsTheme.expenseRed,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
              ],
            ),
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

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(
            color: AnalyticsTheme.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ChartEmptyPlaceholder extends StatelessWidget {
  const _ChartEmptyPlaceholder({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return SizedBox(
      height: 132,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.bar_chart_rounded,
                size: 28,
                color: AnalyticsTheme.textMuted,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                message,
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(
                  color: AnalyticsTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IncomeExpenseFlLineChart extends StatelessWidget {
  const _IncomeExpenseFlLineChart({
    required this.series,
    required this.onBucketSelected,
  });

  final List<IncomeExpensePairPoint> series;
  final ValueChanged<String> onBucketSelected;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    int maxMinor = 0;
    for (final IncomeExpensePairPoint point in series) {
      maxMinor = math.max(
        maxMinor,
        math.max(point.incomeMinor, point.expenseMinor),
      );
    }
    final double maxY = maxMinor > 0 ? maxMinor * 1.15 : 100.0;

    return LineChart(
      LineChartData(
        minY: 0,
        maxY: maxY,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: AnalyticsTheme.dividerHairline,
            strokeWidth: 1,
            dashArray: <int>[3, 3],
          ),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          handleBuiltInTouches: true,
          touchCallback:
              (FlTouchEvent event, LineTouchResponse? touchResponse) {
                if (event is FlTapUpEvent &&
                    touchResponse?.lineBarSpots != null &&
                    touchResponse!.lineBarSpots!.isNotEmpty) {
                  final int idx = touchResponse.lineBarSpots!.first.x
                      .round()
                      .clamp(0, series.length - 1);
                  onBucketSelected(series[idx].bucketKey);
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
                final int idx = spot.x.round().clamp(0, series.length - 1);
                final IncomeExpensePairPoint pt = series[idx];
                final bool isIncome = spot.barIndex == 0;
                final int minor = isIncome ? pt.incomeMinor : pt.expenseMinor;
                final String tag = isIncome ? 'In' : 'Ex';
                return LineTooltipItem(
                  '${pt.label} · $tag ${AnalyticsMoneyFormatter.formatAmount(minor)}',
                  TextStyle(
                    color: isIncome
                        ? AnalyticsTheme.primaryLime
                        : AnalyticsTheme.expenseRed,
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
              reservedSize: 26,
              interval: 1,
              getTitlesWidget: (double value, TitleMeta meta) {
                final int index = value.round();
                if (index < 0 || index >= series.length) {
                  return const SizedBox.shrink();
                }
                final IncomeExpensePairPoint pt = series[index];
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: GestureDetector(
                    onTap: () => onBucketSelected(pt.bucketKey),
                    child: Text(
                      pt.label,
                      maxLines: 1,
                      style: textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: pt.isHighlighted
                            ? AnalyticsTheme.primaryLime
                            : AnalyticsTheme.textSecondary,
                        fontWeight: pt.isHighlighted
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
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
              for (int i = 0; i < series.length; i++)
                FlSpot(i.toDouble(), series[i].incomeMinor.toDouble()),
            ],
            isCurved: true,
            curveSmoothness: 0.22,
            preventCurveOverShooting: true,
            preventCurveOvershootingThreshold: 0,
            color: AnalyticsTheme.primaryLime,
            barWidth: 2.6,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              color: AnalyticsTheme.primaryLime.withValues(alpha: 0.12),
            ),
          ),
          LineChartBarData(
            spots: [
              for (int i = 0; i < series.length; i++)
                FlSpot(i.toDouble(), series[i].expenseMinor.toDouble()),
            ],
            isCurved: true,
            curveSmoothness: 0.22,
            preventCurveOverShooting: true,
            preventCurveOvershootingThreshold: 0,
            color: AnalyticsTheme.expenseRed,
            barWidth: 2.6,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              color: AnalyticsTheme.expenseRed.withValues(alpha: 0.10),
            ),
          ),
        ],
      ),
    );
  }
}
