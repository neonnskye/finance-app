import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import '../../../../../ui/core/widgets/atmospheric_lime_glow.dart';
import '../theme/analytics_theme.dart';

/// Atmospheric neon-lime radial glow layer positioned behind the Analytics top
/// bar and hero region, reusing the app's shared [AtmosphericLimeGlow].
class AnalyticsTopGlowBackdrop extends StatelessWidget {
  /// Creates an [AnalyticsTopGlowBackdrop].
  const AnalyticsTopGlowBackdrop({super.key, this.height = 290});

  /// Vertical reach of the soft top glow.
  final double height;

  @override
  Widget build(BuildContext context) {
    return AtmosphericLimeGlow(height: height);
  }
}

/// Shared top navigation header for Analytics sub-screens with an optional
/// period badge or custom trailing widget.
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
    final String? badgeText = periodBadgeLabel;

    return Row(
      children: [
        Material(
          color: AnalyticsTheme.controlFill,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(AnalyticsTheme.backButtonRadius),
            ),
            side: BorderSide(color: AnalyticsTheme.borderControl, width: 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onBackPressed ?? () => Navigator.of(context).maybePop(),
            child: const SizedBox(
              width: AnalyticsTheme.backButtonSize,
              height: AnalyticsTheme.backButtonSize,
              child: Icon(
                Icons.chevron_left,
                color: AnalyticsTheme.textPrimary,
                size: 22,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AnalyticsTheme.headerTitleStyle,
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.sm),
          trailing!,
        ] else if (badgeText != null && badgeText.isNotEmpty) ...[
          const SizedBox(width: AppSpacing.sm),
          Material(
            color: AnalyticsTheme.pillFill,
            shape: const StadiumBorder(
              side: BorderSide(color: AnalyticsTheme.pillLimeBorder, width: 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPeriodBadgePressed,
              splashColor: AnalyticsTheme.primaryLime.withValues(alpha: 0.14),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 7,
                ),
                child: Text(
                  badgeText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AnalyticsTheme.primaryLime,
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

/// Compact dark-mode top header bar with a subtle translucent rounded back
/// button, short bold white title, and an optional circular neon-lime action
/// button on the right.
class AnalyticsHeaderGlow extends StatelessWidget {
  /// Creates an [AnalyticsHeaderGlow].
  const AnalyticsHeaderGlow({
    super.key,
    required this.title,
    this.onBackPressed,
    this.actionIcon,
    this.actionTooltip,
    this.onActionPressed,
  });

  /// Short screen title displayed beside the back button.
  final String title;

  /// Optional back press handler; defaults to `Navigator.of(context).maybePop()`.
  final VoidCallback? onBackPressed;

  /// Optional icon for a circular solid neon-lime right action button.
  final IconData? actionIcon;

  /// Optional tooltip for the right action button.
  final String? actionTooltip;

  /// Callback for the right action button.
  final VoidCallback? onActionPressed;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Material(
          color: AnalyticsTheme.controlFill,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(AnalyticsTheme.backButtonRadius),
            ),
            side: BorderSide(color: AnalyticsTheme.borderControl, width: 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onBackPressed ?? () => Navigator.of(context).maybePop(),
            child: const SizedBox(
              width: AnalyticsTheme.backButtonSize,
              height: AnalyticsTheme.backButtonSize,
              child: Icon(
                Icons.chevron_left,
                color: AnalyticsTheme.textPrimary,
                size: 22,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AnalyticsTheme.headerTitleStyle,
          ),
        ),
        if (actionIcon != null && onActionPressed != null) ...[
          const SizedBox(width: 10),
          Tooltip(
            message: actionTooltip ?? '',
            child: Material(
              color: AnalyticsTheme.primaryLime,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onActionPressed,
                child: SizedBox(
                  width: AnalyticsTheme.backButtonSize,
                  height: AnalyticsTheme.backButtonSize,
                  child: Icon(
                    actionIcon,
                    color: AnalyticsTheme.onLime,
                    size: 20,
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
