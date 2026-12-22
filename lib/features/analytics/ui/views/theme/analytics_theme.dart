import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';

/// Analytics-local visual tokens for the ultra-minimal dark-mode fintech theme.
///
/// Reuses shared brand tokens from [AppColors] while keeping Analytics-specific
/// semantic accents and layout measurements local to the Analytics module.
abstract final class AnalyticsTheme {
  /// Deep dark canvas background (`#0A0B0A`).
  static const Color canvas = AppColors.darkBackground;

  /// Raised inset container surface (`#151716`).
  static const Color surface = AppColors.darkCardSurface;

  /// Elevated inner tile / control surface (`#1E211F`).
  static const Color surfaceElevated = AppColors.darkSurfaceElevated;

  /// Standard dark border color from the shared app palette (`#262A27`).
  static const Color cardBorder = AppColors.darkCardBorder;

  /// Neutral gray tone for non-anomalous bars and secondary legends.
  static const Color barNeutral = Color(0xFF3A4048);

  /// Primary FinPulse neon-lime brand accent (`#A3F01A`).
  static const Color primaryLime = AppColors.lime;

  /// Solid filled lime badge color for Income rows so white icons stay crisp.
  static const Color incomeBadge = Color(0xFF74C900);

  /// Semantic coral-red accent for Expenses.
  static const Color expenseRed = Color(0xFFFF455E);

  /// Semantic sky-blue accent for Goal Savings.
  static const Color goalBlue = Color(0xFF32C5FF);

  /// Solid amber-orange badge fill for Anomaly Detection.
  static const Color anomalyOrange = Color(0xFFFF7A2F);

  /// Solid royal-blue badge fill for Export Reports.
  static const Color exportBlue = Color(0xFF2563EB);

  /// Dark ink rendered on top of neon-lime fills.
  static const Color onLime = AppColors.onLime;

  /// Primary crisp off-white text color matching [AppColors.darkOnSurface].
  static const Color textPrimary = AppColors.darkOnSurface;

  /// Muted secondary text color matching [AppColors.darkOnSurfaceVariant].
  static const Color textSecondary = AppColors.darkOnSurfaceVariant;

  /// Subtle tertiary / label / chevron color (~38% white).
  static const Color textMuted = Color(0x61FFFFFF);

  /// Subtle 7% white inset border stroke.
  static const Color borderSubtle = Color(0x12FFFFFF);

  /// Subtle 8% white stroke for back button / controls.
  static const Color borderControl = Color(0x14FFFFFF);

  /// Hairline 6% white inset row divider.
  static const Color dividerHairline = Color(0x0FFFFFFF);

  /// Translucent dark fill for back button.
  static const Color controlFill = Color(0x0FFFFFFF);

  /// Translucent dark fill for summary / switcher pill under hero.
  static const Color pillFill = Color(0x0CFFFFFF);

  /// Subtle neon-lime tinted border for the hero pill.
  static const Color pillLimeBorder = Color(0x38A3F01A);

  /// Subtle neon-lime wash for highlighted bar column.
  static const Color barHighlightWash = Color(0x1FA3F01A);

  /// Standard inset container corner radius matching the app's squircle cards.
  static const double insetRadius = 20;

  /// Apple-style continuous-curvature squircle card shape matching
  /// [AppTheme] / [ProfileView] / [AccountsView].
  static final ShapeBorder insetShape = AppShapes.squircle(
    insetRadius,
    side: const BorderSide(color: borderControl, width: 1),
  );

  /// Standard modal bottom sheet top squircle matching the app theme.
  static final ShapeBorder bottomSheetShape = AppShapes.topSquircle(24);

  /// Rounded-square icon badge corner radius.
  static const double badgeRadius = 12;

  /// Rounded-square icon badge size (`42×42`).
  static const double badgeSize = 42;

  /// Compact back button corner radius.
  static const double backButtonRadius = 12;

  /// Compact back button size (`38×38`).
  static const double backButtonSize = 38;

  /// Tabular figure feature list for crisp numeric alignment.
  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  /// Soft atmospheric radial top-down neon-lime glow fading into [canvas].
  static const BoxDecoration headerGlowDecoration = BoxDecoration(
    gradient: RadialGradient(
      center: Alignment(0, -1.05),
      radius: 1.15,
      colors: <Color>[
        Color(0x38A3F01A),
        Color(0x17A3F01A),
        Color(0x05A3F01A),
        Color(0x000A0B0A),
      ],
      stops: <double>[0.0, 0.36, 0.66, 1.0],
    ),
  );

  /// Standard inset container decoration (`#151716`, squircle 20, subtle 8%
  /// white border) matching the app's unified dark theme.
  static final ShapeDecoration insetBoxDecoration = ShapeDecoration(
    color: surface,
    shape: insetShape,
  );

  /// Sleek dark translucent pill decoration with a subtle neon-lime border,
  /// used for compact header controls (period badge, Reset, Select All).
  static const ShapeDecoration headerActionPillDecoration = ShapeDecoration(
    color: pillFill,
    shape: StadiumBorder(side: BorderSide(color: pillLimeBorder, width: 1)),
  );

  /// Header title typography.
  static const TextStyle headerTitleStyle = TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: textPrimary,
  );

  /// Uppercase letter-spaced section header typography.
  static const TextStyle sectionHeaderStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.2,
    color: textMuted,
  );

  /// Muted label rendered directly above the floating hero amount.
  static const TextStyle heroLabelStyle = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.2,
    color: textSecondary,
  );

  /// Hero currency code (~60% of hero digit size) in neon lime.
  static const TextStyle heroCurrencyStyle = TextStyle(
    fontSize: 23,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: primaryLime,
    fontFeatures: tabularFigures,
  );

  /// Hero numeric digits: large, bold, crisp white tabular numerals.
  static const TextStyle heroDigitsStyle = TextStyle(
    fontSize: 38,
    fontWeight: FontWeight.w800,
    letterSpacing: -1.1,
    height: 1.08,
    color: textPrimary,
    fontFeatures: tabularFigures,
  );

  /// Primary row title typography.
  static const TextStyle rowTitleStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    color: textPrimary,
  );

  /// One-word muted row subtitle typography.
  static const TextStyle rowSubtitleStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: textSecondary,
  );

  /// Smaller muted currency code on the right side of inset rows.
  static const TextStyle rowCurrencyStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: textMuted,
    fontFeatures: tabularFigures,
  );

  /// Bold white tabular digits on the right side of inset rows.
  static const TextStyle rowDigitsStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    color: textPrimary,
    fontFeatures: tabularFigures,
  );
}
