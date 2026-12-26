import 'package:material_ui/material_ui.dart';

/// Soft atmospheric neon-lime radial glow anchored at the top edge of a screen.
class AtmosphericLimeGlow extends StatelessWidget {
  const AtmosphericLimeGlow({super.key, this.height = 300, this.alpha = 0.28});

  final double height;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;
    final Color glow = colorScheme.primary;
    final double effectiveAlpha = isDark
        ? alpha
        : (alpha * 1.25).clamp(0.28, 0.36);

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: height,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.0, -1.15),
              radius: 1.35,
              colors: [
                glow.withValues(alpha: effectiveAlpha),
                glow.withValues(alpha: effectiveAlpha * (isDark ? 0.45 : 0.52)),
                glow.withValues(alpha: effectiveAlpha * (isDark ? 0.12 : 0.18)),
                Colors.transparent,
              ],
              stops: const [0.0, 0.38, 0.72, 1.0],
            ),
          ),
        ),
      ),
    );
  }
}
