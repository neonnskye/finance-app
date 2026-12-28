import 'package:material_ui/material_ui.dart';

import '../../../domain/models/analytics_period.dart';
import '../theme/analytics_theme.dart';

/// Segmented toggle bar for Weekly / Monthly / Yearly switching.
class AnalyticsPeriodToggleBar extends StatelessWidget {
  /// Creates an [AnalyticsPeriodToggleBar].
  const AnalyticsPeriodToggleBar({
    super.key,
    required this.selectedPeriod,
    required this.onPeriodSelected,
  });

  /// Currently selected period tab.
  final AnalyticsPeriod selectedPeriod;

  /// Callback invoked when the user taps a period segment.
  final ValueChanged<AnalyticsPeriod> onPeriodSelected;

  // Weekly / Monthly / Yearly Outer Background & boarder
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AnalyticsTheme.surface,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        border: Border.fromBorderSide(
          BorderSide(color: AnalyticsTheme.borderSubtle, width: 1),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            for (final AnalyticsPeriod period in AnalyticsPeriod.values)
              Expanded(
                child: _MinimalPeriodSegment(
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

class _MinimalPeriodSegment extends StatelessWidget {
  const _MinimalPeriodSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  //Selected Tab Fill, Tab Text Color, Size & Word
  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AnalyticsTheme.primaryLime : Colors.transparent,
      borderRadius: const BorderRadius.all(Radius.circular(999)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: selected
                    ? AnalyticsTheme.onLime
                    : AnalyticsTheme.textSecondary,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
