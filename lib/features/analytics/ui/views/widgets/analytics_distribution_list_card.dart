import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import '../theme/analytics_theme.dart';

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
    return DecoratedBox(
      decoration: AnalyticsTheme.insetBoxDecoration,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                color: AnalyticsTheme.textPrimary,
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
                    style: AnalyticsTheme.rowSubtitleStyle,
                  ),
                ),
              )
            else
              Column(
                children: [
                  for (int i = 0; i < rows.length; i++) ...[
                    if (i > 0)
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: AnalyticsTheme.dividerHairline,
                      ),
                    _DistributionTile(
                      row: rows[i],
                      onTap: onRowTap == null
                          ? null
                          : () => onRowTap!(rows[i].id),
                    ),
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
    return Material(
      color: row.isSelected
          ? row.accentColor.withValues(alpha: 0.12)
          : Colors.transparent,
      borderRadius: const BorderRadius.all(Radius.circular(10)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: row.accentColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  row.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: row.isSelected
                        ? AnalyticsTheme.textPrimary
                        : AnalyticsTheme.textSecondary,
                    fontWeight: row.isSelected
                        ? FontWeight.w700
                        : FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                row.valueText,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 14,
                  color: row.accentColor,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
