import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/analytics_preferences.dart';
import '../../../domain/models/analytics_series.dart';
import '../../formatters/analytics_money_formatter.dart';
import '../theme/analytics_theme.dart';
import 'analytics_dot_plot_chart.dart';

/// Comparison chart card displaying past 5 completed months (`Actual`)
/// alongside the forecasted target month (`Est.`).
///
/// Styled in [AnalyticsTheme] (`#151716` inset surface) and supports Bar Graph,
/// Line Trend, and Dot Plot chart preferences. Reused on both
/// `ExpensePredictionScreen` and `AnalyticsDashboardScreen` (when pinned).
class PredictionComparisonChartCard extends StatelessWidget {
  /// Creates a [PredictionComparisonChartCard].
  const PredictionComparisonChartCard({
    super.key,
    required this.title,
    required this.actualBars,
    required this.forecastBar,
    required this.hasData,
    this.chartStyle = AnalyticsChartStyle.bar,
    this.actualColor,
    this.forecastColor,
    this.onHeaderTap,
  });

  /// Card title (for example, `'Past 5 Months vs. Dec Forecast'`).
  final String title;

  /// Up to 5 completed historical monthly totals.
  final List<AnalyticsTimePoint> actualBars;

  /// Target month forecast point (`isHighlighted: true`).
  final AnalyticsTimePoint? forecastBar;

  /// Whether sufficient data exists to plot the chart.
  final bool hasData;

  /// Active chart style preference (`bar`, `line`, or `dotPlot`).
  final AnalyticsChartStyle chartStyle;

  /// Bar/line color for historical actual months.
  final Color? actualColor;

  /// Highlight color for the forecasted target month.
  final Color? forecastColor;

  /// Optional callback invoked when tapping the card header (used when pinned
  /// on the Main Analytics Dashboard to jump to `ExpensePredictionScreen`).
  final VoidCallback? onHeaderTap;

  @override
  Widget build(BuildContext context) {
    final Color resolvedActualColor = actualColor ?? AnalyticsTheme.goalBlue;
    final Color resolvedForecastColor =
        forecastColor ?? AnalyticsTheme.expenseRed;
    final List<AnalyticsTimePoint> combined = <AnalyticsTimePoint>[
      ...actualBars,
      ?forecastBar,
    ];

    int maxMinor = 0;
    for (final AnalyticsTimePoint point in combined) {
      if (point.amountMinor > maxMinor) {
        maxMinor = point.amountMinor;
      }
    }

    final bool showChart = hasData && combined.isNotEmpty && maxMinor > 0;
    final int topTick = _niceScaleTop(maxMinor);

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
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AnalyticsTheme.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _LegendDot(color: resolvedActualColor, label: 'Actual'),
                  const SizedBox(width: 10),
                  _LegendDot(
                    color: resolvedForecastColor,
                    label: 'Est.',
                    highlightLabel: true,
                  ),
                  if (onHeaderTap != null) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: AnalyticsTheme.textMuted,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (!showChart)
              SizedBox(
                height: 150,
                child: Center(
                  child: Text(
                    'No historical monthly expenses available to chart yet.',
                    textAlign: TextAlign.center,
                    style: AnalyticsTheme.rowSubtitleStyle,
                  ),
                ),
              )
            else
              switch (chartStyle) {
                AnalyticsChartStyle.bar => _PredictionBarChart(
                  points: combined,
                  scaleTopMinor: topTick,
                  actualColor: resolvedActualColor,
                  forecastColor: resolvedForecastColor,
                ),
                AnalyticsChartStyle.line => _PredictionLineChart(
                  points: combined,
                  scaleTopMinor: topTick,
                  actualColor: resolvedActualColor,
                  forecastColor: resolvedForecastColor,
                ),
                AnalyticsChartStyle.dotPlot =>
                  AnalyticsDotPlotChart.singleSeries(
                    points: combined,
                    dotColor: resolvedActualColor,
                    highlightedDotColor: resolvedForecastColor,
                    seriesLabel: 'Amount',
                  ),
              },
          ],
        ),
      ),
    );
  }

  static int _niceScaleTop(int maxMinor) {
    if (maxMinor <= 0) {
      return 100000;
    }
    final double raw = maxMinor * 1.15;
    final double magnitude = math
        .pow(10, (math.log(raw) / math.ln10).floor())
        .toDouble();
    final double step = magnitude / 2;
    return (raw / step).ceil() * step.round();
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    this.highlightLabel = false,
  });

  final Color color;
  final String label;
  final bool highlightLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: highlightLabel ? color : AnalyticsTheme.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _PredictionBarChart extends StatelessWidget {
  const _PredictionBarChart({
    required this.points,
    required this.scaleTopMinor,
    required this.actualColor,
    required this.forecastColor,
  });

  final List<AnalyticsTimePoint> points;
  final int scaleTopMinor;
  final Color actualColor;
  final Color forecastColor;

  @override
  Widget build(BuildContext context) {
    final int midTick = (scaleTopMinor * 2 / 3).round();
    final int lowTick = (scaleTopMinor / 3).round();

    return SizedBox(
      height: 186,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 24, right: 6),
            child: SizedBox(
              width: 34,
              height: 132,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _YAxisTick(
                    label: AnalyticsMoneyFormatter.formatCompact(scaleTopMinor),
                  ),
                  _YAxisTick(
                    label: AnalyticsMoneyFormatter.formatCompact(midTick),
                  ),
                  _YAxisTick(
                    label: AnalyticsMoneyFormatter.formatCompact(lowTick),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final AnalyticsTimePoint point in points)
                  Expanded(
                    child: _ForecastBarColumn(
                      point: point,
                      scaleTopMinor: scaleTopMinor,
                      actualColor: actualColor,
                      forecastColor: forecastColor,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PredictionLineChart extends StatelessWidget {
  const _PredictionLineChart({
    required this.points,
    required this.scaleTopMinor,
    required this.actualColor,
    required this.forecastColor,
  });

  final List<AnalyticsTimePoint> points;
  final int scaleTopMinor;
  final Color actualColor;
  final Color forecastColor;

  @override
  Widget build(BuildContext context) {
    final double maxY = math.max(scaleTopMinor.toDouble(), 100);
    final List<FlSpot> spots = <FlSpot>[
      for (int i = 0; i < points.length; i++)
        FlSpot(i.toDouble(), points[i].amountMinor.toDouble()),
    ];

    return SizedBox(
      height: 186,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: math.max(0, points.length - 1).toDouble(),
          minY: 0,
          maxY: maxY,
          clipData: const FlClipData.all(),
          borderData: FlBorderData(show: false),
          lineTouchData: LineTouchData(
            handleBuiltInTouches: true,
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
                  return LineTooltipItem(
                    '$period · ${AnalyticsMoneyFormatter.formatAmount(p.amountMinor)}',
                    TextStyle(
                      color: p.isHighlighted
                          ? forecastColor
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
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: maxY / 3,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: AnalyticsTheme.dividerHairline, strokeWidth: 1),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 38,
                interval: maxY / 3,
                getTitlesWidget: (double value, TitleMeta meta) {
                  if (value <= 0) {
                    return const SizedBox.shrink();
                  }
                  return Text(
                    AnalyticsMoneyFormatter.formatCompact(value.round()),
                    style: TextStyle(
                      fontSize: 10,
                      color: AnalyticsTheme.textMuted,
                    ),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                reservedSize: 24,
                getTitlesWidget: (double value, TitleMeta meta) {
                  final int index = value.round();
                  if (index < 0 || index >= points.length) {
                    return const SizedBox.shrink();
                  }
                  final AnalyticsTimePoint p = points[index];
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      p.label,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: p.isHighlighted
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: p.isHighlighted
                            ? forecastColor
                            : AnalyticsTheme.textSecondary,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              curveSmoothness: 0.22,
              preventCurveOverShooting: true,
              preventCurveOvershootingThreshold: 0,
              color: actualColor,
              barWidth: 2.8,
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    actualColor.withValues(alpha: 0.24),
                    actualColor.withValues(alpha: 0.0),
                  ],
                ),
              ),
              dotData: FlDotData(
                show: true,
                getDotPainter:
                    (FlSpot spot, double _, LineChartBarData _, int i) {
                      final bool isForecast =
                          i >= 0 &&
                          i < points.length &&
                          points[i].isHighlighted;
                      final Color dotColor = isForecast
                          ? forecastColor
                          : actualColor;
                      return FlDotCirclePainter(
                        radius: isForecast ? 5.5 : 3.8,
                        color: dotColor,
                        strokeWidth: 2,
                        strokeColor: AnalyticsTheme.surface,
                      );
                    },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _YAxisTick extends StatelessWidget {
  const _YAxisTick({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          fontSize: 10,
          color: AnalyticsTheme.textMuted,
          fontWeight: FontWeight.w500,
          fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _ForecastBarColumn extends StatelessWidget {
  const _ForecastBarColumn({
    required this.point,
    required this.scaleTopMinor,
    required this.actualColor,
    required this.forecastColor,
  });

  final AnalyticsTimePoint point;
  final int scaleTopMinor;
  final Color actualColor;
  final Color forecastColor;

  static const double _maxBarHeight = 112;

  @override
  Widget build(BuildContext context) {
    final bool isForecast = point.isHighlighted;
    final Color barColor = isForecast ? forecastColor : actualColor;

    final double height = point.amountMinor <= 0 || scaleTopMinor <= 0
        ? 4
        : math.max(
            10,
            (point.amountMinor / scaleTopMinor).clamp(0.0, 1.0) * _maxBarHeight,
          );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (point.amountMinor > 0)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                point.amountMinor >= 100000000
                    ? AnalyticsMoneyFormatter.formatCompact(point.amountMinor)
                    : AnalyticsMoneyFormatter.formatAmount(point.amountMinor),
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10,
                  color: isForecast
                      ? forecastColor
                      : AnalyticsTheme.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            )
          else
            const SizedBox(height: 14),
          const SizedBox(height: 6),
          Container(
            width: 26,
            height: height,
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: const BorderRadius.all(Radius.circular(6)),
            ),
          ),
          const SizedBox(height: 6),
          Divider(
            height: 1,
            thickness: 1,
            color: AnalyticsTheme.dividerHairline,
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              point.label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10.5,
                color: isForecast
                    ? forecastColor
                    : AnalyticsTheme.textSecondary,
                fontWeight: isForecast ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
