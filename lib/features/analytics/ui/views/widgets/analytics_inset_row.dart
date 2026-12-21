import 'package:material_ui/material_ui.dart';

import '../theme/analytics_theme.dart';

/// Account-like grouped list row for the minimal dark Analytics theme.
///
/// Layout:
/// - Left: solid-filled colored rounded-square badge (`42×42`) with a crisp
///   white icon.
/// - Middle: bold white title and a concise one-word muted subtitle.
/// - Right: optional muted smaller currency code + bold white tabular digits,
///   followed by a subtle muted chevron (`>`).
class AnalyticsInsetRow extends StatelessWidget {
  /// Creates an [AnalyticsInsetRow].
  const AnalyticsInsetRow({
    super.key,
    required this.badgeColor,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.currencyCode,
    this.formattedAmount,
    this.showChevron = true,
    this.onTap,
  });

  /// Solid filled background color for the leading rounded-square badge.
  final Color badgeColor;

  /// Crisp white icon displayed inside the badge.
  final IconData icon;

  /// Bold white primary row label.
  final String title;

  /// Short one-word muted subtitle beneath [title].
  final String subtitle;

  /// Optional currency code rendered in smaller muted type beside the amount.
  final String? currencyCode;

  /// Optional formatted tabular monetary amount string.
  final String? formattedAmount;

  /// Whether to show the subtle trailing chevron.
  final bool showChevron;

  /// Tap handler for navigating or opening a read-only details sheet.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final String? amountText = formattedAmount;
    final String? code = currencyCode;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: AnalyticsTheme.primaryLime.withValues(alpha: 0.08),
        highlightColor: Colors.white.withValues(alpha: 0.04),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AnalyticsTheme.badgeRadius),
                  ),
                ),
                child: SizedBox(
                  width: AnalyticsTheme.badgeSize,
                  height: AnalyticsTheme.badgeSize,
                  child: Icon(icon, color: Colors.white, size: 20),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AnalyticsTheme.rowTitleStyle,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AnalyticsTheme.rowSubtitleStyle,
                    ),
                  ],
                ),
              ),
              if (amountText != null) ...[
                const SizedBox(width: 10),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    if (code != null && code.isNotEmpty) ...[
                      Text(code, style: AnalyticsTheme.rowCurrencyStyle),
                      const SizedBox(width: 4),
                    ],
                    Text(amountText, style: AnalyticsTheme.rowDigitsStyle),
                  ],
                ),
              ],
              if (showChevron) ...[
                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AnalyticsTheme.textMuted,
                  size: 20,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
