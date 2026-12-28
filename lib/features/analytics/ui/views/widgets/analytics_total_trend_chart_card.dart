import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import '../../../domain/models/analytics_preferences.dart';
import '../../../domain/models/analytics_series.dart';
import '../../formatters/analytics_money_formatter.dart';
import '../theme/analytics_theme.dart';
import 'analytics_dot_plot_chart.dart';

/// Bordered summary card containing a `TOTAL` headline and an overall trend
/// chart (Line, Bar, or Dot Plot based on user preferences) used across
/// Dashboard, Income, Expense, Goal Savings, and Anomaly Analysis screens.
class AnalyticsTotalTrendChartCard extends StatelessWidget {
  /// Creates an [AnalyticsTotalTrendChartCard].
  const AnalyticsTotalTrendChartCard({
    super.key,
    required this.totalAmountMinor,
    required this.currencyCode,
    required this.points,
    required this.hasData,
    required this.accentColor,
    required this.surfaceColor,
    required this.emptyMessage,
    this.chartStyle = AnalyticsChartStyle.line,
    this.caption = 'TOTAL',
    this.onHeaderTap,
  });

  /// Total amount displayed in the card header (integer minor units).
  final int totalAmountMinor;

  /// ISO 4217 currency code.
  final String currencyCode;

  /// Chronological trend series.
  final List<AnalyticsTimePoint> points;

  /// Whether non-zero trend data exists.
  final bool hasData;

  /// Primary accent color for border, text, line, gradient, and nodes.
  final Color accentColor;

  /// Dark tinted surface color behind the card content.
  final Color surfaceColor;

  /// Visualization chart style chosen in Analytics Customization.
  final AnalyticsChartStyle chartStyle;

  /// Small uppercase caption above the hero total.
  final String caption;

  /// Message shown inside the chart region when [hasData] is `false`.
  final String emptyMessage;

  /// Optional tap callback on the card header (used when pinned on the Main
  /// Analytics Dashboard to jump into the sub-analytics screen).
  final VoidCallback? onHeaderTap;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: AnalyticsTheme.insetBoxDecoration,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onHeaderTap,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (caption.isNotEmpty) ...[
                          Text(
                            caption,
                            style: TextStyle(
                              fontSize: 11,
                              color: accentColor,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                            ),
                          ),
                          const SizedBox(height: 4),
                        ],
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            AnalyticsMoneyFormatter.formatWithCode(
                              totalAmountMinor,
                              currencyCode,
                            ),
                            style: TextStyle(
                              fontSize: 26,
                              color: accentColor,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onHeaderTap != null)
                    Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: AnalyticsTheme.textMuted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (!hasData || points.isEmpty)
              _EmptyTrendRegion(message: emptyMessage, accentColor: accentColor)
            else if (chartStyle == AnalyticsChartStyle.dotPlot)
              AnalyticsDotPlotChart.singleSeries(
                points: points,
                dotColor: accentColor,
                highlightedDotColor: accentColor,
                seriesLabel: caption.isEmpty ? 'Total' : caption,
              )
            else
              SizedBox(
                height: 152,
                width: double.infinity,
                child: switch (chartStyle) {
                  AnalyticsChartStyle.line => _AnalyticsFlLineChart(
                    points: points,
                    currencyCode: currencyCode,
                    accentColor: accentColor,
                    surfaceColor: AnalyticsTheme.surface,
                    gridColor: AnalyticsTheme.dividerHairline,
                    mutedTextColor: AnalyticsTheme.textMuted,
                    labelStyle: textTheme.labelSmall,
                  ),
                  AnalyticsChartStyle.bar => _AnalyticsAreaFlBarChart(
                    points: points,
                    currencyCode: currencyCode,
                    accentColor: accentColor,
                    gridColor: AnalyticsTheme.dividerHairline,
                    mutedTextColor: AnalyticsTheme.textMuted,
                    labelStyle: textTheme.labelSmall,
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

class _AnalyticsFlLineChart extends StatelessWidget {
  const _AnalyticsFlLineChart({
    required this.points,
    required this.currencyCode,
    required this.accentColor,
    required this.surfaceColor,
    required this.gridColor,
    required this.mutedTextColor,
    required this.labelStyle,
  });

  final List<AnalyticsTimePoint> points;
  final String currencyCode;
  final Color accentColor;
  final Color surfaceColor;
  final Color gridColor;
  final Color mutedTextColor;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    int maxMinor = 0;
    for (final AnalyticsTimePoint p in points) {
      if (p.amountMinor > maxMinor) {
        maxMinor = p.amountMinor;
      }
    }
    final double rawMax = maxMinor > 0 ? maxMinor.toDouble() : 100.0;
    final double interval = _niceInterval(rawMax);
    final double maxY = (rawMax / interval).ceilToDouble() * interval;
    final double safeMaxY = math.max(maxY, interval);

    final List<FlSpot> spots = <FlSpot>[
      for (int i = 0; i < points.length; i++)
        FlSpot(i.toDouble(), points[i].amountMinor.toDouble()),
    ];

    final bool hasMultiLineAxis = points.any(
      (AnalyticsTimePoint p) => p.label.contains('\n'),
    );

    return LineChart(
      LineChartData(
        minX: -0.2,
        maxX: math.max(0.2, points.length - 1 + 0.2),
        minY: 0,
        maxY: safeMaxY,
        clipData: const FlClipData.none(),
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
              interval: 1,
              getTitlesWidget: (double value, TitleMeta meta) {
                final int index = value.round();
                if ((value - index).abs() > 0.01 ||
                    index < 0 ||
                    index >= points.length) {
                  return const SizedBox.shrink();
                }
                final AnalyticsTimePoint point = points[index];
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      point.label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      style: labelStyle?.copyWith(
                        fontSize: 10,
                        height: 1.15,
                        color: point.isHighlighted
                            ? accentColor
                            : mutedTextColor,
                        fontWeight: point.isHighlighted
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
        lineTouchData: LineTouchData(
          enabled: true,
          handleBuiltInTouches: true,
          touchTooltipData: LineTouchTooltipData(
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            tooltipBorderRadius: const BorderRadius.all(Radius.circular(10)),
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            tooltipBorder: BorderSide(
              color: accentColor.withValues(alpha: 0.7),
              width: 1,
            ),
            getTooltipColor: (LineBarSpot touchedSpot) => surfaceColor,
            getTooltipItems: (List<LineBarSpot> touchedSpots) {
              return touchedSpots.map((LineBarSpot spot) {
                final int idx = spot.x.round().clamp(0, points.length - 1);
                final AnalyticsTimePoint p = points[idx];
                final String period = p.label.replaceAll('\n', ' ');
                final String amount = AnalyticsMoneyFormatter.formatWithCode(
                  p.amountMinor,
                  currencyCode,
                );
                return LineTooltipItem(
                  '$period · $amount',
                  (labelStyle ?? const TextStyle()).copyWith(
                    color: AnalyticsTheme.textPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                );
              }).toList();
            },
          ),
          getTouchedSpotIndicator:
              (LineChartBarData barData, List<int> spotIndexes) {
                return spotIndexes.map((int index) {
                  return TouchedSpotIndicatorData(
                    FlLine(
                      color: accentColor.withValues(alpha: 0.45),
                      strokeWidth: 1.4,
                      dashArray: const <int>[3, 3],
                    ),
                    FlDotData(
                      show: true,
                      getDotPainter:
                          (
                            FlSpot spot,
                            double percent,
                            LineChartBarData bar,
                            int i,
                          ) => FlDotCirclePainter(
                            radius: 5.5,
                            color: accentColor,
                            strokeWidth: 2,
                            strokeColor: Colors.white,
                          ),
                    ),
                  );
                }).toList();
              },
        ),
        lineBarsData: <LineChartBarData>[
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.30,
            preventCurveOverShooting: true,
            preventCurveOvershootingThreshold: 0,
            color: accentColor,
            barWidth: 2.6,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              getDotPainter:
                  (
                    FlSpot spot,
                    double percent,
                    LineChartBarData bar,
                    int index,
                  ) {
                    final bool highlighted =
                        index >= 0 &&
                        index < points.length &&
                        points[index].isHighlighted;
                    if (highlighted) {
                      return FlDotCirclePainter(
                        radius: 4.5,
                        color: accentColor,
                        strokeWidth: 1.6,
                        strokeColor: surfaceColor,
                      );
                    }
                    return FlDotCirclePainter(
                      radius: 3.6,
                      color: surfaceColor,
                      strokeWidth: 2,
                      strokeColor: accentColor,
                    );
                  },
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  accentColor.withValues(alpha: 0.38),
                  accentColor.withValues(alpha: 0.03),
                ],
              ),
            ),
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

class _EmptyTrendRegion extends StatelessWidget {
  const _EmptyTrendRegion({required this.message, required this.accentColor});

  final String message;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return SizedBox(
      height: 112,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.show_chart_rounded,
                size: 26,
                color: accentColor.withValues(alpha: 0.7),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnalyticsAreaFlBarChart extends StatelessWidget {
  const _AnalyticsAreaFlBarChart({
    required this.points,
    required this.currencyCode,
    required this.accentColor,
    required this.gridColor,
    required this.mutedTextColor,
    required this.labelStyle,
  });

  final List<AnalyticsTimePoint> points;
  final String currencyCode;
  final Color accentColor;
  final Color gridColor;
  final Color mutedTextColor;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    int maxMinor = 0;
    for (final AnalyticsTimePoint p in points) {
      if (p.amountMinor > maxMinor) {
        maxMinor = p.amountMinor;
      }
    }
    final double maxY = maxMinor > 0 ? maxMinor * 1.15 : 100.0;

    return BarChart(
      BarChartData(
        maxY: maxY,
        alignment: BarChartAlignment.spaceAround,
        barTouchData: BarTouchData(
          enabled: true,
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AnalyticsTheme.surface,
            tooltipBorder: BorderSide(color: AnalyticsTheme.borderControl),
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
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
                  final AnalyticsTimePoint p = points[groupIndex];
                  final String period = p.label.replaceAll('\n', ' ');
                  final String amount = AnalyticsMoneyFormatter.formatWithCode(
                    p.amountMinor,
                    currencyCode,
                  );
                  return BarTooltipItem(
                    '$period · $amount',
                    (labelStyle ?? const TextStyle()).copyWith(
                      color: AnalyticsTheme.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      fontFeatures: AnalyticsTheme.tabularFigures,
                    ),
                  );
                },
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: gridColor, strokeWidth: 1),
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
              reservedSize: 24,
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
                    style: labelStyle?.copyWith(
                      fontSize: 10,
                      color: points[idx].isHighlighted
                          ? accentColor
                          : mutedTextColor,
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
        barGroups: [
          for (int i = 0; i < points.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: points[i].amountMinor.toDouble(),
                  width: 16,
                  color: points[i].isHighlighted
                      ? accentColor
                      : accentColor.withValues(alpha: 0.45),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(5),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
