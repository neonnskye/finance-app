import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';

/// Full-width navigation banner card used on the Financial Analytics Dashboard
/// (Expenses Prediction, Anomaly Detection, Export Reports).
class AnalyticsActionBannerCard extends StatelessWidget {
  /// Creates an [AnalyticsActionBannerCard].
  const AnalyticsActionBannerCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconTileColor,
    required this.iconColor,
    required this.onTap,
    this.backgroundColor,
    this.borderColor,
    this.titleColor,
    this.subtitleColor,
    this.chevronColor,
  });

  /// Primary banner title.
  final String title;

  /// Secondary descriptor below [title].
  final String subtitle;

  /// Leading icon displayed inside the rounded badge.
  final IconData icon;

  /// Optional banner fill color; defaults to `colorScheme.surfaceContainerHigh`.
  final Color? backgroundColor;

  /// Optional banner border color; defaults to `colorScheme.outlineVariant`
  /// when using the dark card surface.
  final Color? borderColor;

  /// Optional title color; defaults to `colorScheme.onSurface`.
  final Color? titleColor;

  /// Optional subtitle color; defaults to `colorScheme.onSurfaceVariant`.
  final Color? subtitleColor;

  /// Optional trailing chevron color; defaults to `colorScheme.onSurface`.
  final Color? chevronColor;

  /// Rounded leading icon tile background color.
  final Color iconTileColor;

  /// Leading icon color.
  final Color iconColor;

  /// Callback invoked when the banner is tapped.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Color fill = backgroundColor ?? colorScheme.surfaceContainerHigh;
    final Color? stroke =
        borderColor ??
        (backgroundColor == null ? colorScheme.outlineVariant : null);
    final Color resolvedTitle =
        titleColor ??
        (backgroundColor == null ? colorScheme.onSurface : Colors.white);
    final Color resolvedSubtitle =
        subtitleColor ??
        (backgroundColor == null
            ? colorScheme.onSurfaceVariant
            : Colors.white.withValues(alpha: 0.78));
    final Color resolvedChevron =
        chevronColor ??
        (backgroundColor == null ? colorScheme.onSurface : Colors.white);

    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        side: stroke != null ? BorderSide(color: stroke) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: iconTileColor,
                  borderRadius: const BorderRadius.all(Radius.circular(10)),
                ),
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: Icon(icon, color: iconColor, size: 22),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        color: resolvedTitle,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: resolvedSubtitle,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(
                Icons.chevron_right_rounded,
                color: resolvedChevron,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
