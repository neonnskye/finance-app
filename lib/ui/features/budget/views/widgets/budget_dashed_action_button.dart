import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// Dashed-border action button matching Dhare's Budget Setup entry points
/// (`+ Add New Budget Category`, `+ Add New Fixed Bill`).
class BudgetDashedActionButton extends StatelessWidget {
  /// Creates a [BudgetDashedActionButton].
  const BudgetDashedActionButton({
    super.key,
    required this.label,
    required this.onTap,
  });

  /// Button label displayed in lime text (e.g. `+ Add New Budget Category`).
  final String label;

  /// Callback invoked when tapped.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isLight = colorScheme.brightness == Brightness.light;
    final Color strokeColor = isLight
        ? const Color(0xFF84CC16)
        : AppColors.lime.withValues(alpha: 0.72);
    final Color labelColor = isLight ? const Color(0xFF3F6B00) : AppColors.lime;
    final Color fillColor = isLight
        ? const Color(0xFFF3FBE4)
        : Colors.transparent;

    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: CustomPaint(
          painter: _DashedRectPainter(color: strokeColor, radius: 14),
          child: Container(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fillColor,
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 12,
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelLarge?.copyWith(
                color: labelColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedRectPainter extends CustomPainter {
  const _DashedRectPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    final RRect rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.6, 0.6, size.width - 1.2, size.height - 1.2),
      Radius.circular(radius),
    );
    final Path path = Path()..addRRect(rrect);
    const double dashLength = 6;
    const double dashGap = 4;

    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final double next = (distance + dashLength).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + dashGap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
