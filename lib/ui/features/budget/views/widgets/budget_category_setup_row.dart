import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/currency.dart';
import '../../../../../domain/models/monthly_budget_summary.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

/// Tappable variable budget category row displayed on [BudgetSetupView].
///
/// Displays the category's preserved icon badge, name, assigned monthly amount,
/// and a trailing chevron indicating navigation to [EditBudgetCategoryView].
class BudgetCategorySetupRow extends StatelessWidget {
  /// Creates a [BudgetCategorySetupRow].
  const BudgetCategorySetupRow({
    super.key,
    required this.item,
    required this.currency,
    required this.onTap,
  });

  /// Category budget allocation and metadata.
  final CategoryBudgetProgress item;

  /// Active display currency.
  final Currency currency;

  /// Invoked when the user taps the row to edit this category.
  final VoidCallback onTap;

  static const double _badgeSize = 40;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final String assignedLabel = MoneyFormatter.formatWithCodeMinor(
      item.assignedMinor,
      currency,
    );

    return Semantics(
      button: true,
      label: '${item.category.name}, assigned $assignedLabel',
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 13,
          ),
          child: Row(
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: item.category.badgeBackground,
                  shape: AppShapes.squircle(12),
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
                child: Text(
                  item.category.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                assignedLabel,
                style: textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
