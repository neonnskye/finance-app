import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import '../../../domain/models/analytics_series.dart';
import '../../formatters/analytics_money_formatter.dart';

/// Bordered hero summary card containing a `TOTAL` headline and a gradient
/// area/line chart used on Income, Expense, and Goal Savings Analytics screens.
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
            else ...[
              SizedBox(
                height: 112,
                width: double.infinity,
                child: CustomPaint(
                  painter: _AreaLinePainter(
                    points: points,
                    accentColor: accentColor,
                    surfaceColor: surfaceColor,
                    baselineColor: colorScheme.outlineVariant.withValues(
                      alpha: 0.45,
                    ),
                    labelStyle:
                        textTheme.labelSmall?.copyWith(
                          color: accentColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ) ??
                        TextStyle(
                          color: accentColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  for (final AnalyticsTimePoint point in points)
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          point.label,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: textTheme.labelSmall?.copyWith(
                            height: 1.15,
                            color: point.isHighlighted
                                ? accentColor
                                : colorScheme.onSurfaceVariant,
                            fontWeight: point.isHighlighted
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AreaLinePainter extends CustomPainter {
  const _AreaLinePainter({
    required this.points,
    required this.accentColor,
    required this.surfaceColor,
    required this.baselineColor,
    required this.labelStyle,
  });

  final List<AnalyticsTimePoint> points;
  final Color accentColor;
  final Color surfaceColor;
  final Color baselineColor;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) {
      return;
    }

    const double topPadding = 22;
    const double bottomPadding = 10;
    final double usableHeight = math.max(
      1,
      size.height - topPadding - bottomPadding,
    );
    final double baselineY = size.height - bottomPadding;

    // Subtle baseline divider.
    final Paint baselinePaint = Paint()
      ..color = baselineColor
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, baselineY),
      Offset(size.width, baselineY),
      baselinePaint,
    );

    int maxMinor = 0;
    for (final AnalyticsTimePoint p in points) {
      if (p.amountMinor > maxMinor) {
        maxMinor = p.amountMinor;
      }
    }
    final double safeMax = maxMinor > 0 ? maxMinor.toDouble() : 1.0;

    final int count = points.length;
    final double slotWidth = size.width / count;
    final List<Offset> coordinates = [];
    for (int i = 0; i < count; i++) {
      final double x = slotWidth * (i + 0.5);
      final double ratio = (points[i].amountMinor / safeMax).clamp(0.0, 1.0);
      final double y = baselineY - (ratio * (usableHeight - 10)) - 6;
      coordinates.add(Offset(x, y));
    }

    // Area gradient fill beneath the polyline.
    if (coordinates.length >= 2) {
      final Path fillPath = Path()
        ..moveTo(coordinates.first.dx, baselineY)
        ..lineTo(coordinates.first.dx, coordinates.first.dy);
      for (int i = 1; i < coordinates.length; i++) {
        fillPath.lineTo(coordinates[i].dx, coordinates[i].dy);
      }
      fillPath
        ..lineTo(coordinates.last.dx, baselineY)
        ..close();

      final Paint fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accentColor.withValues(alpha: 0.40),
            accentColor.withValues(alpha: 0.04),
          ],
        ).createShader(Rect.fromLTWH(0, topPadding, size.width, usableHeight));
      canvas.drawPath(fillPath, fillPaint);

      final Path linePath = Path()
        ..moveTo(coordinates.first.dx, coordinates.first.dy);
      for (int i = 1; i < coordinates.length; i++) {
        linePath.lineTo(coordinates[i].dx, coordinates[i].dy);
      }
      final Paint linePaint = Paint()
        ..color = accentColor
        ..strokeWidth = 2.8
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(linePath, linePaint);
    }

    // Data nodes and value labels.
    for (int i = 0; i < coordinates.length; i++) {
      final Offset pos = coordinates[i];
      final AnalyticsTimePoint point = points[i];

      if (point.isHighlighted) {
        canvas.drawCircle(pos, 5.5, Paint()..color = accentColor);
        canvas.drawCircle(
          pos,
          7,
          Paint()
            ..color = surfaceColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      } else {
        canvas.drawCircle(pos, 4.5, Paint()..color = surfaceColor);
        canvas.drawCircle(
          pos,
          4.5,
          Paint()
            ..color = accentColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2,
        );
      }

      if (point.amountMinor > 0) {
        final String valueLabel = _compactOrFullLabel(point.amountMinor);
        final TextPainter painter = TextPainter(
          text: TextSpan(text: valueLabel, style: labelStyle),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: slotWidth + 14);
        final double dx = (pos.dx - painter.width / 2).clamp(
          0.0,
          math.max(0.0, size.width - painter.width),
        );
        final double dy = math.max(0.0, pos.dy - painter.height - 8);
        painter.paint(canvas, Offset(dx, dy));
      }
    }
  }

  String _compactOrFullLabel(int amountMinor) {
    if (amountMinor >= 100000000) {
      return AnalyticsMoneyFormatter.formatCompact(amountMinor);
    }
    return AnalyticsMoneyFormatter.formatAmount(amountMinor);
  }

  @override
  bool shouldRepaint(covariant _AreaLinePainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.surfaceColor != surfaceColor;
  }
}

class _EmptyTrendRegion extends StatelessWidget {
  const _EmptyTrendRegion({required this.message, required this.accentColor});

  final String message;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return SizedBox(
      height: 112,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.show_chart_rounded,
              size: 28,
              color: accentColor.withValues(alpha: 0.75),
            ),
            const SizedBox(height: AppSpacing.sm),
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
    );
  }
}
