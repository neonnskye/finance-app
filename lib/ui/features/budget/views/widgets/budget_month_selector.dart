import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/squircle_inset_card.dart';

/// Month and year navigation bar for the Monthly Budget screen.
class BudgetMonthSelector extends StatelessWidget {
  /// Creates a [BudgetMonthSelector].
  const BudgetMonthSelector({
    super.key,
    required this.selectedMonth,
    required this.onPreviousMonth,
    required this.onNextMonth,
  });

  static final DateFormat _monthYearFormat = DateFormat.yMMMM();

  /// First day of the currently displayed calendar month.
  final DateTime selectedMonth;

  /// Invoked when the user taps the previous month button.
  final VoidCallback onPreviousMonth;

  /// Invoked when the user taps the next month button.
  final VoidCallback onNextMonth;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isLight = colorScheme.brightness == Brightness.light;

    return SquircleInsetCard(
      radius: 16,
      borderColor: isLight ? colorScheme.outlineVariant : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: onPreviousMonth,
              tooltip: 'Previous month',
              constraints: const BoxConstraints(
                minWidth: AppSizes.tapTarget,
                minHeight: AppSizes.tapTarget,
              ),
              icon: Icon(
                Icons.chevron_left_rounded,
                color: colorScheme.onSurface,
              ),
            ),
            Expanded(
              child: Text(
                _monthYearFormat.format(selectedMonth),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              onPressed: onNextMonth,
              tooltip: 'Next month',
              constraints: const BoxConstraints(
                minWidth: AppSizes.tapTarget,
                minHeight: AppSizes.tapTarget,
              ),
              icon: Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
