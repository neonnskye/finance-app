import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Elevated dark squircle container with subtle hairline border matching NewUI
/// grouped cards.
class SquircleInsetCard extends StatelessWidget {
  /// Creates a [SquircleInsetCard].
  const SquircleInsetCard({
    super.key,
    required this.child,
    this.color,
    this.borderColor,
    this.borderWidth = 1,
    this.radius = 20,
  });

  /// Content rendered inside the card.
  final Widget child;

  /// Optional surface background override; defaults to
  /// [ColorScheme.surfaceContainerHigh].
  final Color? color;

  /// Optional border color override; defaults to a subtle white hairline.
  final Color? borderColor;

  /// Border stroke width.
  final double borderWidth;

  /// Continuous corner radius.
  final double radius;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: color ?? colorScheme.surfaceContainerHigh,
      shape: AppShapes.squircle(
        radius,
        side: BorderSide(
          color: borderColor ?? Colors.white.withValues(alpha: 0.08),
          width: borderWidth,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
