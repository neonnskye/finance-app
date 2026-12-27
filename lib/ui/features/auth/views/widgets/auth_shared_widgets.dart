import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// Basic email validation used to show the green check badge in auth inputs.
bool isValidAuthEmail(String value) {
  final String trimmed = value.trim();
  if (trimmed.isEmpty) {
    return false;
  }
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed);
}

/// Circular dark back button placed at the top-left of auth screens.
class AuthBackButton extends StatelessWidget {
  const AuthBackButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;

    return Material(
      color: colorScheme.surfaceContainerHigh,
      shape: CircleBorder(
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Tooltip(
          message: 'Back',
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              Icons.chevron_left_rounded,
              color: colorScheme.onSurface,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }
}

/// Neon-lime squircle brand mark with the 4-bar rising chart glyph.
class AuthBrandLogo extends StatelessWidget {
  const AuthBrandLogo({super.key, this.size = 64, this.showHalo = false});

  final double size;
  final bool showHalo;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final Widget badge = DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.primary,
        shape: AppShapes.squircle(size * 0.28),
      ),
      child: SizedBox(
        width: size,
        height: size,
        child: Padding(
          padding: EdgeInsets.all(size * 0.24),
          child: CustomPaint(
            painter: _BrandBarsPainter(color: colorScheme.onPrimary),
          ),
        ),
      ),
    );

    if (!showHalo) {
      return badge;
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colorScheme.primary.withValues(alpha: 0.14),
      ),
      child: Padding(padding: const EdgeInsets.all(14), child: badge),
    );
  }
}

class _BrandBarsPainter extends CustomPainter {
  const _BrandBarsPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final double barWidth = size.width * 0.14;
    final double gap = (size.width - barWidth * 4) / 3;
    final List<double> heights = [0.34, 0.56, 0.44, 0.78];

    for (int i = 0; i < 4; i++) {
      final double x = i * (barWidth + gap);
      final double h = size.height * heights[i];
      final double top = size.height - h;
      final RRect rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, top, barWidth, h),
        Radius.circular(barWidth / 2),
      );
      canvas.drawRRect(rect, paint);

      if (i == 3) {
        final double dotRadius = barWidth * 0.62;
        canvas.drawCircle(
          Offset(x + barWidth / 2, top - dotRadius * 0.35),
          dotRadius,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BrandBarsPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Dark squircle input field used across Login and Sign Up screens.
class AuthInputField extends StatelessWidget {
  const AuthInputField({
    super.key,
    required this.controller,
    required this.hintText,
    this.leadingIcon,
    this.leadingWidget,
    this.trailingWidget,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String hintText;
  final IconData? leadingIcon;
  final Widget? leadingWidget;
  final Widget? trailingWidget;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.surfaceContainerHigh,
        shape: AppShapes.squircle(
          16,
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : colorScheme.outlineVariant,
          ),
        ),
      ),
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            if (leadingWidget != null) ...[
              const SizedBox(width: 10),
              leadingWidget!,
            ] else if (leadingIcon != null) ...[
              const SizedBox(width: 16),
              Icon(leadingIcon, color: colorScheme.onSurfaceVariant, size: 20),
            ],
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: controller,
                obscureText: obscureText,
                keyboardType: keyboardType,
                textInputAction: textInputAction,
                autofillHints: autofillHints,
                onChanged: onChanged,
                onSubmitted: onSubmitted,
                style: textTheme.bodyLarge?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w500,
                ),
                cursorColor: colorScheme.primary,
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  hintText: hintText,
                  hintStyle: textTheme.bodyLarge?.copyWith(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ),
            if (trailingWidget != null) ...[
              trailingWidget!,
              const SizedBox(width: 12),
            ] else
              const SizedBox(width: 16),
          ],
        ),
      ),
    );
  }
}

/// Circular green validation badge shown on valid email fields.
class AuthValidCheckBadge extends StatelessWidget {
  const AuthValidCheckBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      child: SizedBox(
        width: 24,
        height: 24,
        child: Icon(Icons.check_rounded, color: colorScheme.primary, size: 15),
      ),
    );
  }
}

/// Compact neon-lime rounded checkbox matching the auth designs.
class AuthCheckbox extends StatelessWidget {
  const AuthCheckbox({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;

    return GestureDetector(
      onTap: () => onChanged(!value),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: value ? colorScheme.primary : Colors.transparent,
            borderRadius: const BorderRadius.all(Radius.circular(5)),
            border: Border.all(
              color: value
                  ? colorScheme.primary
                  : isDark
                  ? Colors.white.withValues(alpha: 0.25)
                  : colorScheme.outline,
              width: 1.5,
            ),
          ),
          child: value
              ? Icon(
                  Icons.check_rounded,
                  size: 14,
                  color: colorScheme.onPrimary,
                )
              : null,
        ),
      ),
    );
  }
}

/// Full-width stadium neon-lime primary action button.
class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.showArrow = false,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool showArrow;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton(
        onPressed: isLoading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          disabledBackgroundColor: colorScheme.primary.withValues(alpha: 0.45),
          shape: const StadiumBorder(),
        ),
        child: isLoading
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: colorScheme.onPrimary,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  if (showArrow) ...[
                    const SizedBox(width: 8),
                    Icon(
                      Icons.arrow_forward_rounded,
                      color: colorScheme.onPrimary,
                      size: 18,
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

/// Centered label flanked by subtle horizontal dividers.
class AuthSocialDivider extends StatelessWidget {
  const AuthSocialDivider({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Color lineColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : colorScheme.outlineVariant;

    return Row(
      children: [
        Expanded(child: Divider(color: lineColor, height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            label,
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(child: Divider(color: lineColor, height: 1)),
      ],
    );
  }
}

/// Side-by-side Apple and Google dark squircle social sign-in buttons.
class AuthSocialButtonsRow extends StatelessWidget {
  const AuthSocialButtonsRow({
    super.key,
    required this.onAppleTap,
    required this.onGoogleTap,
  });

  final VoidCallback onAppleTap;
  final VoidCallback onGoogleTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _SocialTileButton(
          tooltip: 'Continue with Apple',
          onTap: onAppleTap,
          child: Icon(
            Icons.apple_rounded,
            color: colorScheme.onSurface,
            size: 26,
          ),
        ),
        const SizedBox(width: 16),
        _SocialTileButton(
          tooltip: 'Continue with Google',
          onTap: onGoogleTap,
          child: const SizedBox(
            width: 22,
            height: 22,
            child: CustomPaint(painter: _GoogleLogoPainter()),
          ),
        ),
      ],
    );
  }
}

class _SocialTileButton extends StatelessWidget {
  const _SocialTileButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;

    return Material(
      color: colorScheme.surfaceContainerHigh,
      shape: AppShapes.squircle(
        16,
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(width: 120, height: 52, child: Center(child: child)),
        ),
      ),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double strokeWidth = size.width * 0.21;
    final Rect rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );

    final Paint arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    // Blue arc (right / bottom-right)
    arcPaint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.18, math.pi * 0.42, false, arcPaint);

    // Green arc (bottom)
    arcPaint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, math.pi * 0.24, math.pi * 0.52, false, arcPaint);

    // Yellow arc (left)
    arcPaint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, math.pi * 0.76, math.pi * 0.44, false, arcPaint);

    // Red arc (top)
    arcPaint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, math.pi * 1.20, math.pi * 0.56, false, arcPaint);

    // Blue horizontal bar
    final Paint barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.50,
        size.height * 0.50 - strokeWidth * 0.45,
        size.width * 0.46,
        strokeWidth * 0.9,
      ),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
