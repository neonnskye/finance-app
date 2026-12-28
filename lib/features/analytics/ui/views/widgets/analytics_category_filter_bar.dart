import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import '../../../domain/analytics_constants.dart';
import '../theme/analytics_theme.dart';

/// Descriptor for one selectable filter option in [AnalyticsCategoryFilterBar].
class AnalyticsFilterOption {
  /// Creates an immutable [AnalyticsFilterOption].
  const AnalyticsFilterOption({
    required this.id,
    required this.label,
    this.color,
  });

  /// Identifier passed to the selection callback (`null` represents "All").
  final String? id;

  /// Display text rendered inside the pill.
  final String label;

  /// Optional category-specific accent color chosen by the user.
  final Color? color;
}

/// Horizontal scrollable category/goal filter bar used on Income, Expense,
/// Goal Savings, and Anomaly Analysis screens.
class AnalyticsCategoryFilterBar extends StatelessWidget {
  /// Creates an [AnalyticsCategoryFilterBar].
  const AnalyticsCategoryFilterBar({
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
    final List<AnalyticsFilterOption> visibleOptions = options
        .where(
          (AnalyticsFilterOption option) =>
              option.id?.toLowerCase() !=
              AnalyticsConstants.hiddenCustomCategoryKey,
        )
        .toList(growable: false);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (int i = 0; i < visibleOptions.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.sm),
            _FilterPillItem(
              option: visibleOptions[i],
              selected:
                  visibleOptions[i].id != null &&
                  visibleOptions[i].id == selectedId,
              isIndicatorOnly: visibleOptions[i].id == null,
              selectedFillColor: selectedFillColor,
              selectedForegroundColor: selectedForegroundColor,
              onTap: visibleOptions[i].id == null
                  ? null
                  : () => onSelected(visibleOptions[i].id),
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
    required this.isIndicatorOnly,
    required this.selectedFillColor,
    required this.selectedForegroundColor,
    required this.onTap,
  });

  final AnalyticsFilterOption option;
  final bool selected;
  final bool isIndicatorOnly;
  final Color selectedFillColor;
  final Color selectedForegroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color activeFill = option.color ?? selectedFillColor;
    final Color activeForeground = option.color != null
        ? (activeFill.computeLuminance() > 0.45
              ? AnalyticsTheme.onLime
              : Colors.white)
        : selectedForegroundColor;

    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!selected && option.color != null) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: option.color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
          ],
          Text(
            option.label,
            style: TextStyle(
              fontSize: 13,
              color: selected
                  ? activeForeground
                  : isIndicatorOnly
                  ? AnalyticsTheme.textPrimary
                  : AnalyticsTheme.textSecondary,
              fontWeight: selected || isIndicatorOnly
                  ? FontWeight.w700
                  : FontWeight.w600,
            ),
          ),
          if (selected && option.id != null) ...[
            const SizedBox(width: 6),
            Icon(Icons.check_rounded, size: 15, color: activeForeground),
          ],
        ],
      ),
    );

    final ShapeBorder shape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.all(Radius.circular(999)),
      side: BorderSide(
        color: selected ? activeFill : AnalyticsTheme.borderSubtle,
      ),
    );

    if (isIndicatorOnly || onTap == null) {
      return DecoratedBox(
        decoration: ShapeDecoration(
          color: AnalyticsTheme.surface,
          shape: shape,
        ),
        child: content,
      );
    }

    return Material(
      color: selected ? activeFill : AnalyticsTheme.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: content),
    );
  }
}
