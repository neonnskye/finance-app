import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import '../../../domain/models/analytics_period.dart';

/// Rounded lime-bordered segmented control for switching between Weekly,
/// Monthly, and Yearly analytics views.
class AnalyticsPeriodSelector extends StatelessWidget {
  /// Creates an [AnalyticsPeriodSelector].
  const AnalyticsPeriodSelector({
    super.key,
    required this.selectedPeriod,
    required this.onPeriodSelected,
  });

  /// Currently selected period.
  final AnalyticsPeriod selectedPeriod;

  /// Callback invoked when the user selects a period tab.
  final ValueChanged<AnalyticsPeriod> onPeriodSelected;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        border: Border.all(
          color: colorScheme.primary.withValues(alpha: 0.7),
          width: 1.25,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            for (final AnalyticsPeriod period in AnalyticsPeriod.values)
              Expanded(
                child: _PeriodSegment(
                  label: period.label,
                  selected: period == selectedPeriod,
                  onTap: () => onPeriodSelected(period),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PeriodSegment extends StatelessWidget {
  const _PeriodSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: selected ? colorScheme.primary : Colors.transparent,
      borderRadius: const BorderRadius.all(Radius.circular(999)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 10,
          ),
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelLarge?.copyWith(
                color: selected
                    ? colorScheme.onPrimary
                    : colorScheme.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
