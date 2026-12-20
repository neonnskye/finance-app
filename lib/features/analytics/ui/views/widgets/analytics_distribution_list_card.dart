import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';

/// Immutable row item rendered inside [AnalyticsDistributionListCard].
class AnalyticsDistributionRow {
  /// Creates an [AnalyticsDistributionRow].
  const AnalyticsDistributionRow({
    required this.id,
    required this.label,
    required this.valueText,
    required this.accentColor,
    this.isSelected = false,
  });

  /// Identifier passed back when tapped.
  final String id;

  /// Left-aligned stream, category, or goal name.
  final String label;

  /// Right-aligned formatted amount or target progress string.
  final String valueText;

  /// Dot and value accent color.
  final Color accentColor;

  /// Whether this row matches the currently selected filter.
  final bool isSelected;
}

/// Dark rounded card listing income streams, expense categories, or savings
/// targets with colored dots and right-aligned formatted values.
class AnalyticsDistributionListCard extends StatelessWidget {
  /// Creates an [AnalyticsDistributionListCard].
  const AnalyticsDistributionListCard({
    super.key,
    required this.title,
    required this.rows,
    required this.emptyMessage,
    this.onRowTap,
  });

  /// Section title at the top of the card.
  final String title;

  /// Dynamic list of rows to display.
  final List<AnalyticsDistributionRow> rows;

  /// Message displayed when [rows] is empty.
  final String emptyMessage;

  /// Optional callback invoked when a row is tapped.
  final ValueChanged<String>? onRowTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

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
              style: textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Center(
                  child: Text(
                    emptyMessage,
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              Column(
                children: [
                  for (int i = 0; i < rows.length; i++) ...[
                    _DistributionTile(
                      row: rows[i],
                      onTap: onRowTap == null
                          ? null
                          : () => onRowTap!(rows[i].id),
                    ),
                    if (i < rows.length - 1) const SizedBox(height: 4),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _DistributionTile extends StatelessWidget {
  const _DistributionTile({required this.row, this.onTap});

  final AnalyticsDistributionRow row;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: row.isSelected
          ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.7)
          : Colors.transparent,
      borderRadius: const BorderRadius.all(Radius.circular(10)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: row.accentColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  row.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    color: row.isSelected
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                    fontWeight: row.isSelected
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                row.valueText,
                maxLines: 1,
                style: textTheme.titleSmall?.copyWith(
                  color: row.accentColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
