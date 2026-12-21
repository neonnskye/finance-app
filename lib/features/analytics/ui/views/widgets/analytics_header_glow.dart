import 'package:material_ui/material_ui.dart';

import '../theme/analytics_theme.dart';

/// Atmospheric neon-lime radial glow layer positioned behind the Analytics top
/// bar and hero region, fading seamlessly into [AnalyticsTheme.canvas].
class AnalyticsTopGlowBackdrop extends StatelessWidget {
  /// Creates an [AnalyticsTopGlowBackdrop].
  const AnalyticsTopGlowBackdrop({super.key, this.height = 290});

  /// Vertical reach of the soft top glow.
  final double height;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: const DecoratedBox(
          decoration: AnalyticsTheme.headerGlowDecoration,
        ),
      ),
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
