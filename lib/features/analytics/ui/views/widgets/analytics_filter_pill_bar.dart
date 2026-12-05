import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';

/// Descriptor for one selectable filter pill in [AnalyticsFilterPillBar].
class AnalyticsFilterOption {
  /// Creates an immutable [AnalyticsFilterOption].
  const AnalyticsFilterOption({required this.id, required this.label});

  /// Identifier passed to the selection callback (`null` represents "All").
  final String? id;

  /// Display text rendered inside the pill.
  final String label;
}

/// Horizontal scrollable filter pill bar used on Income, Expense, and Goal
/// Savings analytics screens.
class AnalyticsFilterPillBar extends StatelessWidget {
  /// Creates an [AnalyticsFilterPillBar].
  const AnalyticsFilterPillBar({
    super.key,
    required this.options,
    required this.selectedId,
    required this.selectedFillColor,
    required this.selectedForegroundColor,
    required this.onSelected,
  });

  /// Ordered filter pills (typically starting with `'All (N)'`).
  final List<AnalyticsFilterOption> options;

  /// Currently active option ID (`null` when "All" is selected).
  final String? selectedId;

  /// Background color of the active pill.
  final Color selectedFillColor;

  /// Text and checkmark color of the active pill.
  final Color selectedForegroundColor;

  /// Callback invoked when a pill is tapped.
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (int i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.sm),
            _FilterPillItem(
              option: options[i],
              selected: options[i].id == selectedId,
              selectedFillColor: selectedFillColor,
              selectedForegroundColor: selectedForegroundColor,
              onTap: () => onSelected(options[i].id),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterPillItem extends StatelessWidget {
  const _FilterPillItem({
    required this.option,
    required this.selected,
    required this.selectedFillColor,
    required this.selectedForegroundColor,
    required this.onTap,
  });

  final AnalyticsFilterOption option;
  final bool selected;
  final Color selectedFillColor;
  final Color selectedForegroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: selected ? selectedFillColor : colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        side: BorderSide(
          color: selected ? selectedFillColor : colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                option.label,
                style: textTheme.labelLarge?.copyWith(
                  color: selected
                      ? selectedForegroundColor
                      : colorScheme.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              if (selected && option.id != null) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: selectedForegroundColor,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
