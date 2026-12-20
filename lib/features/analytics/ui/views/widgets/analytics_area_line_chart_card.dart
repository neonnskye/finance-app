import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import '../../../domain/models/analytics_series.dart';
import '../../formatters/analytics_money_formatter.dart';

/// Bordered hero summary card containing a `TOTAL` headline and a gradient
/// area/line chart powered by `fl_chart`, used across Income, Expense, Goal
/// Savings, and Anomaly Analysis screens.
class AnalyticsAreaLineChartCard extends StatelessWidget {
  /// Creates an [AnalyticsAreaLineChartCard].
  const AnalyticsAreaLineChartCard({
    super.key,
    required this.totalAmountMinor,
    required this.currencyCode,
    required this.points,
    required this.hasData,
    required this.accentColor,
    required this.surfaceColor,
    required this.emptyMessage,
    this.caption = 'TOTAL',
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

  /// Small uppercase caption above the hero total.
  final String caption;

  /// Message shown inside the chart region when [hasData] is `false`.
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        border: Border.all(color: accentColor, width: 1.25),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (caption.isNotEmpty) ...[
              Text(
                caption,
                style: textTheme.labelSmall?.copyWith(
                  color: accentColor,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                AnalyticsMoneyFormatter.formatWithCode(
                  totalAmountMinor,
                  currencyCode,
                ),
                style: textTheme.headlineMedium?.copyWith(
                  color: accentColor,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (!hasData || points.isEmpty)
              _EmptyTrendRegion(message: emptyMessage, accentColor: accentColor)
            else
              SizedBox(
                height: 152,
                width: double.infinity,
                child: _AnalyticsFlLineChart(
                  points: points,
                  currencyCode: currencyCode,
                  accentColor: accentColor,
                  surfaceColor: surfaceColor,
                  gridColor: colorScheme.outlineVariant.withValues(alpha: 0.30),
                  mutedTextColor: colorScheme.onSurfaceVariant,
                  labelStyle: textTheme.labelSmall,
                ),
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
                    color: Colors.white,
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
