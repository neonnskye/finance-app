import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/analytics_series.dart';
import '../../formatters/analytics_money_formatter.dart';
import '../theme/analytics_theme.dart';

/// Single colored dot placed on an [AnalyticsDotPlotRow].
class AnalyticsDotMarker {
  /// Creates an [AnalyticsDotMarker].
  const AnalyticsDotMarker({
    required this.valueMinor,
    required this.color,
    required this.seriesLabel,
    this.radius = 5.5,
  });

  /// Monetary value in integer minor units (cents).
  final int valueMinor;

  /// Dot fill color.
  final Color color;

  /// Short series name shown in tooltips (for example, `'Income'`, `'Expenses'`).
  final String seriesLabel;

  /// Dot radius in logical pixels.
  final double radius;
}

/// One horizontal row (period) inside [AnalyticsDotPlotChart].
class AnalyticsDotPlotRow {
  /// Creates an [AnalyticsDotPlotRow].
  const AnalyticsDotPlotRow({
    required this.label,
    required this.dots,
    this.bucketKey,
    this.isHighlighted = false,
    this.trackFromZero = false,
  });

  /// Left Y-axis period label (for example, `'Jul'`, `'Week 1'`, `'2026'`).
  final String label;

  /// One or more [AnalyticsDotMarker] points plotted horizontally on this row.
  final List<AnalyticsDotMarker> dots;

  /// Optional bucket key forwarded when the user taps a dot or row label.
  final String? bucketKey;

  /// Whether this period row is highlighted (for example, active/anomaly/est.).
  final bool isHighlighted;

  /// When `true` (single-series dot plot), draws the soft horizontal capsule
  /// track from `0` to the dot; when `false` (multi-series dumbbell plot),
  /// draws the capsule track strictly between the row's min and max dots.
  final bool trackFromZero;
}

/// Horizontal Dot / Dumbbell Plot powered by `fl_chart` [ScatterChart],
/// styled to match [AnalyticsTheme] (`#151716` surface, subtle vertical
/// gridlines, soft horizontal range connector bars, crisp colored dots, left
/// period labels, and bottom amount ticks).
class AnalyticsDotPlotChart extends StatelessWidget {
  /// Creates an [AnalyticsDotPlotChart].
  const AnalyticsDotPlotChart({
    super.key,
    required this.rows,
    this.onRowTapped,
  });

  /// Ordered rows rendered top-to-bottom (first item at top, last at bottom).
  final List<AnalyticsDotPlotRow> rows;

  /// Optional callback invoked with [AnalyticsDotPlotRow.bucketKey] when a
  /// dot or row label is tapped.
  final ValueChanged<String>? onRowTapped;

  static const double _leftAxisWidth = 48;
  static const double _bottomAxisHeight = 26;
  static const double _rightPadding = 12;
  static const double _rowHeight = 34;

  /// Builds a multi-series Dumbbell Dot Plot for Income vs Expenses.
  factory AnalyticsDotPlotChart.incomeVsExpense({
    Key? key,
    required List<IncomeExpensePairPoint> series,
    ValueChanged<String>? onBucketSelected,
  }) {
    return AnalyticsDotPlotChart(
      key: key,
      onRowTapped: onBucketSelected,
      rows: [
        for (final IncomeExpensePairPoint pt in series)
          AnalyticsDotPlotRow(
            label: _compactAxisLabel(pt.label),
            bucketKey: pt.bucketKey,
            isHighlighted: pt.isHighlighted,
            trackFromZero: false,
            dots: <AnalyticsDotMarker>[
              AnalyticsDotMarker(
                valueMinor: pt.incomeMinor,
                color: AnalyticsTheme.primaryLime,
                seriesLabel: 'Income',
                radius: pt.isHighlighted ? 6.2 : 5.5,
              ),
              AnalyticsDotMarker(
                valueMinor: pt.expenseMinor,
                color: AnalyticsTheme.expenseRed,
                seriesLabel: 'Expenses',
                radius: pt.isHighlighted ? 6.2 : 5.5,
              ),
            ],
          ),
      ],
    );
  }

  /// Builds a single-series horizontal Dot Plot for Total, Category Breakdown,
  /// Anomaly, or Prediction series.
  factory AnalyticsDotPlotChart.singleSeries({
    Key? key,
    required List<AnalyticsTimePoint> points,
    required Color dotColor,
    Color? highlightedDotColor,
    String seriesLabel = 'Amount',
    ValueChanged<String>? onPointTapped,
  }) {
    final Color hiColor = highlightedDotColor ?? dotColor;
    return AnalyticsDotPlotChart(
      key: key,
      onRowTapped: onPointTapped,
      rows: [
        for (final AnalyticsTimePoint pt in points)
          AnalyticsDotPlotRow(
            label: _compactAxisLabel(pt.label),
            bucketKey: pt.bucketKey,
            isHighlighted: pt.isHighlighted,
            trackFromZero: true,
            dots: <AnalyticsDotMarker>[
              AnalyticsDotMarker(
                valueMinor: pt.amountMinor,
                color: pt.isHighlighted ? hiColor : dotColor,
                seriesLabel: seriesLabel,
                radius: pt.isHighlighted ? 6.4 : 5.4,
              ),
            ],
          ),
      ],
    );
  }

  static String _compactAxisLabel(String raw) {
    final String single = raw.replaceAll('\n', ' ').trim();
    if (single.toLowerCase().startsWith('week ')) {
      final RegExpMatch? m = RegExp(
        r'^week\s+(\d+)',
        caseSensitive: false,
      ).firstMatch(single);
      if (m != null) {
        return 'W${m.group(1)}';
      }
    }
    return single;
  }

  static double _niceInterval(double rawMax) {
    if (rawMax <= 0) {
      return 25000;
    }
    final double target = rawMax / 4.0;
    final double magnitude = math
        .pow(10, (math.log(target) / math.ln10).floor())
        .toDouble();
    final double normalized = target / magnitude;
    if (normalized <= 1.0) {
      return magnitude;
    }
    if (normalized <= 2.0) {
      return 2.0 * magnitude;
    }
    if (normalized <= 2.5) {
      return 2.5 * magnitude;
    }
    if (normalized <= 5.0) {
      return 5.0 * magnitude;
    }
    return 10.0 * magnitude;
  }

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const SizedBox.shrink();
    }

    int maxMinor = 0;
    for (final AnalyticsDotPlotRow row in rows) {
      for (final AnalyticsDotMarker dot in row.dots) {
        if (dot.valueMinor > maxMinor) {
          maxMinor = dot.valueMinor;
        }
      }
    }

    final double rawMax = maxMinor > 0 ? maxMinor.toDouble() : 100.0;
    final double interval = _niceInterval(rawMax);
    final double maxX = math.max(
      interval * 4,
      (rawMax / interval).ceilToDouble() * interval,
    );

    final int count = rows.length;
    final double chartHeight = math.max(
      176,
      count * _rowHeight + _bottomAxisHeight,
    );

    // Map row[0] to the top (y = count - 1) and row[count - 1] to the bottom (y = 0).
    final List<ScatterSpot> spots = <ScatterSpot>[];
    final List<({AnalyticsDotPlotRow row, AnalyticsDotMarker dot})> spotMeta =
        <({AnalyticsDotPlotRow row, AnalyticsDotMarker dot})>[];
    for (int i = 0; i < count; i++) {
      final AnalyticsDotPlotRow row = rows[i];
      final double y = (count - 1 - i).toDouble();
      for (final AnalyticsDotMarker dot in row.dots) {
        spots.add(
          ScatterSpot(
            dot.valueMinor.toDouble(),
            y,
            dotPainter: FlDotCirclePainter(
              radius: dot.radius,
              color: dot.color,
              strokeWidth: 0,
            ),
          ),
        );
        spotMeta.add((row: row, dot: dot));
      }
    }

    return SizedBox(
      height: chartHeight,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                _leftAxisWidth,
                0,
                _rightPadding,
                _bottomAxisHeight,
              ),
              child: CustomPaint(
                painter: _DotPlotTrackPainter(rows: rows, maxX: maxX),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: _rightPadding),
            child: ScatterChart(
              ScatterChartData(
                minX: 0,
                maxX: maxX,
                minY: -0.5,
                maxY: count - 0.5,
                clipData: const FlClipData.none(),
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  show: true,
                  drawHorizontalLine: false,
                  drawVerticalLine: true,
                  verticalInterval: interval,
                  getDrawingVerticalLine: (_) => const FlLine(
                    color: AnalyticsTheme.dividerHairline,
                    strokeWidth: 1,
                  ),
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
                      reservedSize: _leftAxisWidth,
                      interval: 1,
                      getTitlesWidget: (double value, TitleMeta meta) {
                        if ((value - value.roundToDouble()).abs() > 0.01) {
                          return const SizedBox.shrink();
                        }
                        final int rowIndex = count - 1 - value.round();
                        if (rowIndex < 0 || rowIndex >= count) {
                          return const SizedBox.shrink();
                        }
                        final AnalyticsDotPlotRow row = rows[rowIndex];
                        return SideTitleWidget(
                          meta: meta,
                          space: 8,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap:
                                onRowTapped != null &&
                                    row.bucketKey != null &&
                                    row.bucketKey!.isNotEmpty
                                ? () => onRowTapped!(row.bucketKey!)
                                : null,
                            child: Text(
                              row.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: row.isHighlighted
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: row.isHighlighted
                                    ? AnalyticsTheme.textPrimary
                                    : AnalyticsTheme.textSecondary,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: _bottomAxisHeight,
                      interval: interval,
                      getTitlesWidget: (double value, TitleMeta meta) {
                        if (value < 0 || value > maxX + 0.01) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 6,
                          child: Text(
                            value == 0
                                ? '0'
                                : AnalyticsMoneyFormatter.formatCompact(
                                    value.round(),
                                  ),
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 10,
                              color: AnalyticsTheme.textMuted,
                              fontWeight: FontWeight.w500,
                              fontFeatures: AnalyticsTheme.tabularFigures,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                scatterSpots: spots,
                scatterTouchData: ScatterTouchData(
                  enabled: true,
                  handleBuiltInTouches: true,
                  touchCallback:
                      (FlTouchEvent event, ScatterTouchResponse? response) {
                        if (onRowTapped == null || event is! FlTapUpEvent) {
                          return;
                        }
                        final int? idx = response?.touchedSpot?.spotIndex;
                        if (idx != null && idx >= 0 && idx < spotMeta.length) {
                          final String? key = spotMeta[idx].row.bucketKey;
                          if (key != null && key.isNotEmpty) {
                            onRowTapped!(key);
                          }
                        }
                      },
                  touchTooltipData: ScatterTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipColor: (_) => AnalyticsTheme.surfaceElevated,
                    getTooltipItems: (ScatterSpot touchedSpot) {
                      final int idx = spots.indexOf(touchedSpot);
                      final String amountText =
                          AnalyticsMoneyFormatter.formatCompact(
                            touchedSpot.x.round(),
                          );
                      if (idx < 0 || idx >= spotMeta.length) {
                        return ScatterTooltipItem(
                          amountText,
                          textStyle: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AnalyticsTheme.textPrimary,
                          ),
                        );
                      }
                      final ({AnalyticsDotPlotRow row, AnalyticsDotMarker dot})
                      meta = spotMeta[idx];
                      return ScatterTooltipItem(
                        '${meta.row.label} · ${meta.dot.seriesLabel}\n$amountText',
                        textStyle: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: meta.dot.color,
                          fontFeatures: AnalyticsTheme.tabularFigures,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DotPlotTrackPainter extends CustomPainter {
  const _DotPlotTrackPainter({required this.rows, required this.maxX});

  final List<AnalyticsDotPlotRow> rows;
  final double maxX;

  @override
  void paint(Canvas canvas, Size size) {
    if (rows.isEmpty || maxX <= 0 || size.width <= 0 || size.height <= 0) {
      return;
    }

    final Paint trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.11)
      ..style = PaintingStyle.fill;

    final int count = rows.length;
    const double trackHeight = 7.0;

    for (int i = 0; i < count; i++) {
      final AnalyticsDotPlotRow row = rows[i];
      if (row.dots.isEmpty) {
        continue;
      }

      double minVal = row.trackFromZero ? 0 : double.infinity;
      double maxVal = 0;
      for (final AnalyticsDotMarker dot in row.dots) {
        final double v = dot.valueMinor.toDouble();
        if (v < minVal) {
          minVal = v;
        }
        if (v > maxVal) {
          maxVal = v;
        }
      }
      if (!minVal.isFinite || maxVal <= minVal) {
        continue;
      }

      final double centerY = ((i + 0.5) / count) * size.height;
      final double startX = (minVal / maxX).clamp(0.0, 1.0) * size.width;
      final double endX = (maxVal / maxX).clamp(0.0, 1.0) * size.width;

      final RRect capsule = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          startX,
          centerY - (trackHeight / 2),
          endX,
          centerY + (trackHeight / 2),
        ),
        const Radius.circular(trackHeight / 2),
      );
      canvas.drawRRect(capsule, trackPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _DotPlotTrackPainter oldDelegate) {
    return oldDelegate.rows != rows || oldDelegate.maxX != maxX;
  }
}
