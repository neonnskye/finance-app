import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/monthly_budget_summary.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/squircle_inset_card.dart';

/// Monthly budget summary card matching Dhare's Budget Progress Display design:
/// Total Income & Assigned header, overall utilization progress bar, and the
/// three bordered KPI tiles (Total Used, Total Available, Unassigned).
class MonthlyBudgetOverviewCard extends StatelessWidget {
  /// Creates a [MonthlyBudgetOverviewCard].
  const MonthlyBudgetOverviewCard({super.key, required this.summary});

  static const Color _usedAmber = Color(0xFFF59E0B);
  static const double _progressBarHeight = 8;

  /// Computed monthly budget summary for the selected period.
  final MonthlyBudgetSummary summary;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final String incomeLabel = MoneyFormatter.formatWithCodeMinor(
      summary.totalIncomeMinor,
      summary.currency,
    );
    final String assignedLabel = MoneyFormatter.formatWithCodeMinor(
      summary.totalAssignedMinor,
      summary.currency,
    );
    final String usedLabel = MoneyFormatter.formatWithCodeMinor(
      summary.totalUsedMinor,
      summary.currency,
    );
    final String availableLabel = summary.totalAvailableMinor < 0
        ? '-${MoneyFormatter.formatWithCodeMinor(summary.totalAvailableMinor.abs(), summary.currency)}'
        : MoneyFormatter.formatWithCodeMinor(
            summary.totalAvailableMinor,
            summary.currency,
          );
    final String unassignedLabel = summary.unassignedMinor < 0
        ? '-${MoneyFormatter.formatWithCodeMinor(summary.unassignedMinor.abs(), summary.currency)}'
        : MoneyFormatter.formatWithCodeMinor(
            summary.unassignedMinor,
            summary.currency,
          );

    final Color availableAccent = summary.isOverBudget
        ? AppColors.darkError
        : AppColors.lime;
    final Color progressColor = summary.isOverBudget
        ? AppColors.darkError
        : AppColors.lime;

    return SquircleInsetCard(
      radius: 20,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Total Income: $incomeLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelLarge?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    'Assigned: $assignedLabel',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelLarge?.copyWith(
                      color: AppColors.lime,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(999)),
              child: LinearProgressIndicator(
                value: summary.usedProgress,
                minHeight: _progressBarHeight,
                backgroundColor: Colors.white.withValues(alpha: 0.10),
                valueColor: AlwaysStoppedAnimation<Color>(progressColor),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: _BudgetMetricTile(
                    label: 'Total Used',
                    amount: usedLabel,
                    accentColor: _usedAmber,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _BudgetMetricTile(
                    label: 'Total Available',
                    amount: availableLabel,
                    accentColor: availableAccent,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _BudgetMetricTile(
                    label: 'Unassigned',
                    amount: unassignedLabel,
                    accentColor: AppColors.darkError,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BudgetMetricTile extends StatelessWidget {
  const _BudgetMetricTile({
    required this.label,
    required this.amount,
    required this.accentColor,
  });

  final String label;
  final String amount;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: accentColor.withValues(alpha: 0.08),
        shape: AppShapes.squircle(
          14,
          side: BorderSide(color: accentColor.withValues(alpha: 0.72)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: textTheme.labelSmall?.copyWith(
                color: accentColor,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                amount,
                maxLines: 1,
                style: textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
