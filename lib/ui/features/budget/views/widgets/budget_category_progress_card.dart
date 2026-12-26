import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/currency.dart';
import '../../../../../domain/models/monthly_budget_summary.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/squircle_inset_card.dart';

/// Category budget progress row matching Dhare's Budget Progress Display design:
/// category icon badge, category name + assigned cap, remaining/over-budget
/// amount, and utilization progress bar.
class BudgetCategoryProgressCard extends StatelessWidget {
  /// Creates a [BudgetCategoryProgressCard].
  const BudgetCategoryProgressCard({
    super.key,
    required this.item,
    required this.currency,
  });

  static const double _badgeSize = 40;
  static const double _progressBarHeight = 6;
  static const double _progressTrackAlpha = 0.18;
  static const double _badgeBorderAlpha = 0.35;

  /// Computed progress data for this category.
  final CategoryBudgetProgress item;

  /// Display currency for formatting monetary values.
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final String assignedFormatted = MoneyFormatter.formatWithCodeMinor(
      item.assignedMinor,
      currency,
    );
    final String rightAmount = item.isOverBudget
        ? MoneyFormatter.formatWithCodeMinor(item.overBudgetMinor, currency)
        : MoneyFormatter.formatWithCodeMinor(item.availableMinor, currency);
    final String rightSubtitle = item.isOverBudget
        ? 'over budget'
        : 'available';
    final Color categoryColor = item.category.accentColor;
    final Color barColor = item.isOverBudget
        ? AppColors.darkError
        : categoryColor;

    return SquircleInsetCard(
      key: ValueKey<String>('progress_card_${item.category.id}'),
      radius: 18,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: item.category.badgeBackground,
                    shape: AppShapes.squircle(
                      12,
                      side: BorderSide(
                        color: categoryColor.withValues(
                          alpha: _badgeBorderAlpha,
                        ),
                      ),
                    ),
                  ),
                  child: SizedBox(
                    width: _badgeSize,
                    height: _badgeSize,
                    child: Icon(
                      item.category.icon,
                      color: item.category.iconColor,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.category.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Assigned: $assignedFormatted',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      rightAmount,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        color: item.isOverBudget
                            ? AppColors.darkError
                            : colorScheme.onSurface,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      rightSubtitle,
                      style: textTheme.bodySmall?.copyWith(
                        color: item.isOverBudget
                            ? AppColors.darkError
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(999)),
              child: LinearProgressIndicator(
                key: ValueKey<String>('progress_bar_${item.category.id}'),
                value: item.progress,
                minHeight: _progressBarHeight,
                backgroundColor: barColor.withValues(
                  alpha: _progressTrackAlpha,
                ),
                valueColor: AlwaysStoppedAnimation<Color>(barColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
