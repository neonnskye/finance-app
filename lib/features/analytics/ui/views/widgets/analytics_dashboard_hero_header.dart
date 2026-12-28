import 'package:material_ui/material_ui.dart';

import '../theme/analytics_theme.dart';

/// Dashboard hero header rendered directly on [AnalyticsTheme.canvas] with no
/// enclosing card.
///
/// Renders a small muted label above (no trailing colon), a neon-lime currency
/// prefix (~60% size) inline with large crisp tabular digits, and an optional
/// compact translucent summary pill underneath.
class AnalyticsDashboardHeroHeader extends StatelessWidget {
  /// Creates an [AnalyticsDashboardHeroHeader].
  const AnalyticsDashboardHeroHeader({
    super.key,
    required this.label,
    required this.currencyCode,
    required this.formattedAmount,
    this.pill,
  });

  /// Short muted descriptor above the figure (no trailing colon).
  final String label;

  /// Currency code displayed in neon lime (for example, `'LKR'`).
  final String currencyCode;

  /// Formatted numeric amount string (computed from integer cents).
  final String formattedAmount;

  /// Optional compact translucent pill shown below the hero figure.
  final Widget? pill;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AnalyticsTheme.heroLabelStyle,
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  TextSpan(
                    text: '$currencyCode ',
                    style: AnalyticsTheme.heroCurrencyStyle,
                  ),
                  TextSpan(
                    text: formattedAmount,
                    style: AnalyticsTheme.heroDigitsStyle,
                  ),
                ],
              ),
              maxLines: 1,
            ),
          ),
          if (pill != null) ...[const SizedBox(height: 16), pill!],
        ],
      ),
    );
  }
}

/// Compact dark translucent summary pill with a subtle neon-lime tinted border
/// placed directly beneath [AnalyticsDashboardHeroHeader].
class AnalyticsSummaryPill extends StatelessWidget {
  /// Creates an [AnalyticsSummaryPill].
  const AnalyticsSummaryPill({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
  });

  /// Pill contents.
  final Widget child;

  /// Inner padding around [child].
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AnalyticsTheme.pillFill,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        border: Border.fromBorderSide(
          BorderSide(color: AnalyticsTheme.pillLimeBorder, width: 1),
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}
