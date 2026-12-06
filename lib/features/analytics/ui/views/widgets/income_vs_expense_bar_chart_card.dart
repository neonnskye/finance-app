import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import '../../../domain/models/analytics_series.dart';
import 'analytics_colors.dart';

/// Grouped Income vs Expenses vertical bar chart card displayed on the
/// Financial Analytics Dashboard.
class IncomeVsExpenseBarChartCard extends StatelessWidget {
  /// Creates an [IncomeVsExpenseBarChartCard].
  const IncomeVsExpenseBarChartCard({
    super.key,
    required this.series,
    required this.hasData,
    required this.onBucketSelected,
    this.rangeLabel = '',
    this.emptyMessage = 'No income or expense activity in this period yet.',
  });

  /// Chronological paired income and expense totals.
  final List<IncomeExpensePairPoint> series;

  /// Whether at least one non-zero bar exists in [series].
  final bool hasData;

  /// Dynamic date range suffix appended to the chart title (for example,
  /// `'May – Oct'`).
  final String rangeLabel;

  /// Message rendered when [hasData] is `false`.
  final String emptyMessage;

  /// Callback invoked when the user taps a period bucket column.
  final ValueChanged<String> onBucketSelected;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String heading = rangeLabel.isEmpty
        ? 'Income vs Expenses'
        : 'Income vs Expenses ($rangeLabel)';

    int maxMinor = 0;
    for (final IncomeExpensePairPoint point in series) {
      maxMinor = math.max(
        maxMinor,
        math.max(point.incomeMinor, point.expenseMinor),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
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
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                const _LegendDot(
                  color: AnalyticsColors.incomeAccent,
                  label: 'In',
                ),
                const SizedBox(width: 10),
                const _LegendDot(
                  color: AnalyticsColors.expenseKpiFill,
                  label: 'Ex',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (!hasData || series.isEmpty)
              _ChartEmptyPlaceholder(message: emptyMessage)
            else
              SizedBox(
                height: 162,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final IncomeExpensePairPoint point in series)
                      Expanded(
                        child: _GroupedBarColumn(
                          point: point,
                          maxMinor: maxMinor,
                          onTap: () => onBucketSelected(point.bucketKey),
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

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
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
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _GroupedBarColumn extends StatelessWidget {
  const _GroupedBarColumn({
    required this.point,
    required this.maxMinor,
    required this.onTap,
  });

  final IncomeExpensePairPoint point;
  final int maxMinor;
  final VoidCallback onTap;

  static const double _maxBarHeight = 104;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final double incomeHeight = _barHeight(point.incomeMinor);
    final double expenseHeight = _barHeight(point.expenseMinor);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: point.isHighlighted
                      ? AnalyticsColors.activeBarHighlight.withValues(
                          alpha: 0.75,
                        )
                      : Colors.transparent,
                  borderRadius: const BorderRadius.all(Radius.circular(10)),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _VerticalBar(
                        height: incomeHeight,
                        color: AnalyticsColors.incomeAccent,
                      ),
                      const SizedBox(width: 3),
                      _VerticalBar(
                        height: expenseHeight,
                        color: AnalyticsColors.expenseKpiFill,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Divider(
            height: 1,
            thickness: 1,
            color: colorScheme.outlineVariant.withValues(alpha: 0.4),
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
                    ? AnalyticsColors.incomeAccent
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

  double _barHeight(int amountMinor) {
    if (amountMinor <= 0 || maxMinor <= 0) {
      return 3;
    }
    return math.max(8, (amountMinor / maxMinor) * _maxBarHeight);
  }
}

class _VerticalBar extends StatelessWidget {
  const _VerticalBar({required this.height, required this.color});

  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
      ),
    );
  }
}

class _ChartEmptyPlaceholder extends StatelessWidget {
  const _ChartEmptyPlaceholder({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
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
                color: colorScheme.onSurfaceVariant,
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
      ),
    );
  }
}
