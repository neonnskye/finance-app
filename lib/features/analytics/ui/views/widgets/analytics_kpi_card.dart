import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';
import 'analytics_colors.dart';

/// Vibrant summary KPI breakdown card displayed in the 3-card row on the
/// Financial Analytics Dashboard.
class AnalyticsKpiCard extends StatelessWidget {
  /// Creates an [AnalyticsKpiCard].
  const AnalyticsKpiCard({
    super.key,
    required this.title,
    required this.currencyCode,
    required this.formattedAmount,
    required this.backgroundColor,
    required this.onTap,
    this.footerLabel = 'Breakdown',
  });

  /// Short KPI title (for example, `'Income'`, `'Expenses'`, `'Goal Savings'`).
  final String title;

  /// Currency code displayed above the amount (for example, `'LKR'`).
  final String currencyCode;

  /// Formatted numeric amount string computed from live/injected state.
  final String formattedAmount;

  /// Solid card background color.
  final Color backgroundColor;

  /// Footer label indicating tap-to-open breakdown.
  final String footerLabel;

  /// Callback invoked when the card is tapped.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: backgroundColor,
      borderRadius: const BorderRadius.all(Radius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: AnalyticsColors.onVibrantDark,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelMedium?.copyWith(
                        color: AnalyticsColors.onVibrantDark,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                currencyCode,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelSmall?.copyWith(
                  color: AnalyticsColors.onVibrantDark.withValues(alpha: 0.8),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formattedAmount,
                  maxLines: 1,
                  style: textTheme.titleLarge?.copyWith(
                    color: AnalyticsColors.onVibrantDark,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      footerLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: AnalyticsColors.onVibrantDark.withValues(
                          alpha: 0.85,
                        ),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 14,
                    color: AnalyticsColors.onVibrantDark.withValues(
                      alpha: 0.85,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
