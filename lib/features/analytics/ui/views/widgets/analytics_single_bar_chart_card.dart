import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import '../../../domain/models/analytics_series.dart';
import '../../formatters/analytics_money_formatter.dart';

/// Breakdown card displaying a dynamic title, primary formatted total, optional
/// inline secondary text (such as budget limit or goal target), optional
/// progress bar, and a rounded vertical bar chart.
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
    this.secondaryAmountText,
    this.secondaryAmountColor,
    this.progressRatio,
    this.progressColor,
    this.valueLabelColor,
    this.highlightedValueLabelColor,
    this.highlightedAxisLabelColor,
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

  /// Standard bar fill color.
  final Color barColor;

  /// Highlighted bar fill color (for example, peak spend or latest period).
  final Color highlightedBarColor;

  /// Label color above non-highlighted bars; defaults to [barColor].
  final Color? valueLabelColor;

  /// Optional label color above highlighted bars; defaults to [highlightedBarColor].
  final Color? highlightedValueLabelColor;

  /// Optional x-axis label color for highlighted bars.
  final Color? highlightedAxisLabelColor;

  /// Message rendered when [hasData] is `false`.
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String? secondary = secondaryAmountText;
    final double? progress = progressRatio;

    int maxMinor = 0;
    for (final AnalyticsTimePoint p in points) {
      if (p.amountMinor > maxMinor) {
        maxMinor = p.amountMinor;
      }
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                Text(
                  primaryAmountText,
                  style: textTheme.titleLarge?.copyWith(
                    color: primaryAmountColor,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                if (secondary != null && secondary.isNotEmpty)
                  Text(
                    secondary,
                    style: textTheme.labelMedium?.copyWith(
                      color:
                          secondaryAmountColor ?? colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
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
                  backgroundColor: colorScheme.surfaceContainerHighest,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    progressColor ?? colorScheme.primary,
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            if (!hasData || points.isEmpty)
              _EmptyBarsPlaceholder(message: emptyMessage)
            else
              SizedBox(
                height: 146,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final AnalyticsTimePoint point in points)
                      Expanded(
                        child: _SingleBarColumn(
                          point: point,
                          maxMinor: maxMinor,
                          barColor: barColor,
                          highlightedBarColor: highlightedBarColor,
                          valueLabelColor: valueLabelColor ?? barColor,
                          highlightedValueLabelColor:
                              highlightedValueLabelColor ?? highlightedBarColor,
                          highlightedAxisLabelColor:
                              highlightedAxisLabelColor ?? highlightedBarColor,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SingleBarColumn extends StatelessWidget {
  const _SingleBarColumn({
    required this.point,
    required this.maxMinor,
    required this.barColor,
    required this.highlightedBarColor,
    required this.valueLabelColor,
    required this.highlightedValueLabelColor,
    required this.highlightedAxisLabelColor,
  });

  final AnalyticsTimePoint point;
  final int maxMinor;
  final Color barColor;
  final Color highlightedBarColor;
  final Color valueLabelColor;
  final Color highlightedValueLabelColor;
  final Color highlightedAxisLabelColor;

  static const double _maxBarHeight = 76;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final double height = point.amountMinor <= 0 || maxMinor <= 0
        ? 4
        : math.max(10, (point.amountMinor / maxMinor) * _maxBarHeight);
    final Color activeBarColor = point.isHighlighted
        ? highlightedBarColor
        : barColor;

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
                style: textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: point.isHighlighted
                      ? highlightedValueLabelColor
                      : valueLabelColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            const SizedBox(height: 14),
          const SizedBox(height: 6),
          Container(
            width: 24,
            height: height,
            decoration: BoxDecoration(
              color: activeBarColor,
              borderRadius: const BorderRadius.all(Radius.circular(5)),
            ),
          ),
          const SizedBox(height: 6),
          Divider(
            height: 1,
            thickness: 1,
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              point.label,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: textTheme.labelSmall?.copyWith(
                height: 1.15,
                color: point.isHighlighted
                    ? highlightedAxisLabelColor
                    : colorScheme.onSurfaceVariant,
                fontWeight: point.isHighlighted
                    ? FontWeight.w700
                    : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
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
