import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';

/// Vibrant full-width navigation banner card used on the Financial Analytics
/// Dashboard (Expenses Prediction, Anomaly Detection, Export Reports).
class AnalyticsActionBannerCard extends StatelessWidget {
  /// Creates an [AnalyticsActionBannerCard].
  const AnalyticsActionBannerCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.backgroundColor,
    required this.iconTileColor,
    required this.iconColor,
    required this.onTap,
  });

  /// Primary banner title.
  final String title;

  /// Secondary descriptor below [title].
  final String subtitle;

  /// Leading icon displayed inside the rounded badge.
  final IconData icon;

  /// Banner fill color.
  final Color backgroundColor;

  /// Rounded leading icon tile background color.
  final Color iconTileColor;

  /// Leading icon color.
  final Color iconColor;

  /// Callback invoked when the banner is tapped.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: backgroundColor,
      borderRadius: const BorderRadius.all(Radius.circular(16)),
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
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Icon(
                Icons.chevron_right_rounded,
                color: Colors.white,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
