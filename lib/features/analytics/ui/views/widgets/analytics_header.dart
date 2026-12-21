import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import '../theme/analytics_theme.dart';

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
            color: AnalyticsTheme.primaryLime,
            borderRadius: const BorderRadius.all(Radius.circular(999)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPeriodBadgePressed,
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
                    color: AnalyticsTheme.onLime,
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
