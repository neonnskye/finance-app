import 'package:material_ui/material_ui.dart';

/// Soft atmospheric neon-lime radial glow anchored at the top edge of a screen.
class AtmosphericLimeGlow extends StatelessWidget {
  const AtmosphericLimeGlow({super.key, this.height = 300, this.alpha = 0.28});

  final double height;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    final Color lime = Theme.of(context).colorScheme.primary;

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
                lime.withValues(alpha: alpha),
                lime.withValues(alpha: alpha * 0.4),
                lime.withValues(alpha: alpha * 0.1),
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
