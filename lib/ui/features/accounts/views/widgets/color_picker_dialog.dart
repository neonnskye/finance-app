import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

class ColorPickerDialog extends StatefulWidget {
  const ColorPickerDialog({super.key, required this.initialColor});

  final Color initialColor;

  @override
  State<ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<ColorPickerDialog> {
  static const double _wheelSize = 220;

  late HSVColor _hsvColor;

  @override
  void initState() {
    super.initState();
    _hsvColor = HSVColor.fromColor(widget.initialColor);
  }

  Color get _selectedColor => _hsvColor.toColor();

  String get _hexLabel {
    final int argb = _selectedColor.toARGB32();
    final String rgbHex = (argb & 0x00FFFFFF)
        .toRadixString(16)
        .padLeft(6, '0')
        .toUpperCase();
    return '#$rgbHex';
  }

  void _updateFromLocalPosition(Offset localPosition) {
    const double radius = _wheelSize / 2;
    final double dx = localPosition.dx - radius;
    final double dy = localPosition.dy - radius;
    final double distance = math.sqrt(dx * dx + dy * dy);
    final double saturation = (distance / radius).clamp(0.0, 1.0);
    double hue = math.atan2(dy, dx) * 180 / math.pi;
    if (hue < 0) {
      hue += 360;
    }
    setState(() {
      _hsvColor = _hsvColor.withHue(hue).withSaturation(saturation);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      backgroundColor: colorScheme.surfaceContainerHigh,
      title: const Text('Pick Custom Color'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onPanDown: (DragDownDetails details) =>
                _updateFromLocalPosition(details.localPosition),
            onPanUpdate: (DragUpdateDetails details) =>
                _updateFromLocalPosition(details.localPosition),
            child: SizedBox(
              width: _wheelSize,
              height: _wheelSize,
              child: CustomPaint(
                painter: _ColorWheelPainter(hsvColor: _hsvColor),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Text(
                'Brightness',
                style: textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              Expanded(
                child: Slider(
                  value: _hsvColor.value,
                  min: 0.15,
                  max: 1.0,
                  activeColor: colorScheme.primary,
                  onChanged: (double value) {
                    setState(() {
                      _hsvColor = _hsvColor.withValue(value);
                    });
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: _selectedColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: colorScheme.outlineVariant),
                ),
                child: const SizedBox(width: 32, height: 32),
              ),
              const SizedBox(width: 12),
              Text(
                _hexLabel,
                style: textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_selectedColor),
          style: FilledButton.styleFrom(
            backgroundColor: colorScheme.primary,
            foregroundColor: colorScheme.onPrimary,
          ),
          child: const Text('Select Color'),
        ),
      ],
    );
  }
}

class _ColorWheelPainter extends CustomPainter {
  const _ColorWheelPainter({required this.hsvColor});

  final HSVColor hsvColor;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double radius = math.min(size.width, size.height) / 2;
    final Rect rect = Rect.fromCircle(center: center, radius: radius);

    final List<Color> hueColors = [
      for (int deg = 0; deg <= 360; deg += 60)
        HSVColor.fromAHSV(1, deg % 360.0, 1, hsvColor.value).toColor(),
    ];

    final Paint huePaint = Paint()
      ..shader = SweepGradient(colors: hueColors).createShader(rect);
    canvas.drawCircle(center, radius, huePaint);

    final Color centerColor = HSVColor.fromAHSV(
      1,
      0,
      0,
      hsvColor.value,
    ).toColor();
    final Paint saturationPaint = Paint()
      ..shader = RadialGradient(
        colors: [centerColor, centerColor.withValues(alpha: 0)],
      ).createShader(rect);
    canvas.drawCircle(center, radius, saturationPaint);

    final double angle = hsvColor.hue * math.pi / 180;
    final double thumbDist = hsvColor.saturation * radius;
    final Offset thumbCenter = Offset(
      center.dx + math.cos(angle) * thumbDist,
      center.dy + math.sin(angle) * thumbDist,
    );

    canvas.drawCircle(thumbCenter, 10, Paint()..color = hsvColor.toColor());
    canvas.drawCircle(
      thumbCenter,
      10,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(covariant _ColorWheelPainter oldDelegate) {
    return oldDelegate.hsvColor != hsvColor;
  }
}
