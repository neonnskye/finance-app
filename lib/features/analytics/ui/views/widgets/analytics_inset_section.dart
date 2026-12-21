import 'package:material_ui/material_ui.dart';

import '../theme/analytics_theme.dart';

/// Muted uppercase letter-spaced section heading (never displays a subtotal on
/// the right).
class AnalyticsSectionLabel extends StatelessWidget {
  /// Creates an [AnalyticsSectionLabel].
  const AnalyticsSectionLabel({super.key, required this.title});

  /// Section title (automatically uppercased).
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 10),
      child: Text(
        title.toUpperCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AnalyticsTheme.sectionHeaderStyle,
      ),
    );
  }
}

/// Groups multiple Analytics list rows inside ONE raised `#151716` inset
/// container with a subtle 7% white border and thin inset hairline dividers
/// between rows.
class AnalyticsInsetSection extends StatelessWidget {
  /// Creates an [AnalyticsInsetSection].
  const AnalyticsInsetSection({
    super.key,
    this.title,
    required this.children,
    this.dividerIndent = 69,
  });

  /// Uppercase muted section header rendered above the inset box (omitted when
  /// `null` or empty).
  final String? title;

  /// Ordered rows rendered inside the single grouped inset container.
  final List<Widget> children;

  /// Left indent for the hairline divider between rows (defaults to aligning
  /// cleanly with row text past the 42px icon badge).
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null && title!.isNotEmpty)
          AnalyticsSectionLabel(title: title!),
        DecoratedBox(
          decoration: AnalyticsTheme.insetBoxDecoration,
          child: ClipRRect(
            borderRadius: const BorderRadius.all(
              Radius.circular(AnalyticsTheme.insetRadius),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: dividerIndent,
                      endIndent: 14,
                      color: AnalyticsTheme.dividerHairline,
                    ),
                  children[i],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Single raised `#151716` inset container with an optional muted uppercase
/// section header above it, used to house charts and standalone blocks.
class AnalyticsInsetCard extends StatelessWidget {
  /// Creates an [AnalyticsInsetCard].
  const AnalyticsInsetCard({
    super.key,
    this.sectionTitle,
    required this.child,
    this.padding = const EdgeInsets.all(15),
  });

  /// Optional uppercase muted section header above the inset container.
  final String? sectionTitle;

  /// Card body widget.
  final Widget child;

  /// Inner padding around [child].
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final String? heading = sectionTitle;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (heading != null && heading.isNotEmpty)
          AnalyticsSectionLabel(title: heading),
        DecoratedBox(
          decoration: AnalyticsTheme.insetBoxDecoration,
          child: Padding(padding: padding, child: child),
        ),
      ],
    );
  }
}

/// Account-like grouped list row for the minimal dark Analytics theme.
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

  /// Short muted subtitle beneath [title].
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
