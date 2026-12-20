import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';

/// Shared top navigation header for all Analytics screens.
class AnalyticsHeader extends StatelessWidget {
  /// Creates an [AnalyticsHeader].
  const AnalyticsHeader({
    super.key,
    required this.title,
    this.onBackPressed,
    this.periodBadgeLabel,
    this.onPeriodBadgePressed,
    this.trailing,
  });

  /// Screen title displayed next to the back button.
  final String title;

  /// Optional back action; defaults to `Navigator.of(context).maybePop()`.
  final VoidCallback? onBackPressed;

  /// Optional right-aligned period badge text (for example, `'Monthly : 2026'`).
  final String? periodBadgeLabel;

  /// Optional callback invoked when the period badge is tapped.
  final VoidCallback? onPeriodBadgePressed;

  /// Optional custom trailing widget (replaces the default period badge when
  /// provided).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String? badgeText = periodBadgeLabel;

    return Row(
      children: [
        Material(
          color: colorScheme.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            side: BorderSide(color: colorScheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onBackPressed ?? () => Navigator.of(context).maybePop(),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(Icons.chevron_left, color: colorScheme.onSurface),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleLarge?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.sm),
          trailing!,
        ] else if (badgeText != null && badgeText.isNotEmpty) ...[
          const SizedBox(width: AppSpacing.sm),
          Material(
            color: colorScheme.primary,
            borderRadius: const BorderRadius.all(Radius.circular(10)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPeriodBadgePressed,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                child: Text(
                  badgeText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
