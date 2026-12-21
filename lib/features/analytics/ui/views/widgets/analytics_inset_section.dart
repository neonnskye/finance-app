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
