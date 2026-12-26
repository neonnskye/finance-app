import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';

/// Analytics-local visual tokens for the ultra-minimal fintech theme.
///
/// Automatically adapts between FinPulse Dark Mode (deep charcoal + neon lime)
/// and FinPulse Light Mode (crisp white + soft sage + forest emerald) by
/// reading [appThemeController].
abstract final class AnalyticsTheme {
  static bool get _isDark => appThemeController.isDarkMode;

  /// Canvas background (`#0A0B0A` dark / `#FFFFFF` light).
  static Color get canvas =>
      _isDark ? AppColors.darkBackground : AppColors.lightBackground;

  /// Raised inset container surface (`#151716` dark / `#F5F7F6` light).
  static Color get surface =>
      _isDark ? AppColors.darkCardSurface : AppColors.lightCardSurface;

  /// Elevated inner tile / control surface (`#1E211F` dark / `#EDF2EE` light).
  static Color get surfaceElevated =>
      _isDark ? AppColors.darkSurfaceElevated : AppColors.lightSurfaceElevated;

  /// Standard card border color (`#262A27` dark / `#E1E8E3` light).
  static Color get cardBorder =>
      _isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder;

  /// Neutral gray tone for non-anomalous bars and secondary legends.
  static Color get barNeutral =>
      _isDark ? const Color(0xFF3A4048) : const Color(0xFFCBD5CF);

  /// Primary FinPulse brand accent (`#A3F01A` dark / `#1E7E3E` light).
  static Color get primaryLime =>
      _isDark ? AppColors.lime : AppColors.lightPrimary;

  /// Solid filled badge color for Income rows so white icons stay crisp.
  static Color get incomeBadge =>
      _isDark ? const Color(0xFF74C900) : const Color(0xFF1E7E3E);

  /// Semantic coral-red accent for Expenses.
  static Color get expenseRed =>
      _isDark ? const Color(0xFFFF455E) : const Color(0xFFE11D48);

  /// Semantic sky-blue accent for Goal Savings.
  static Color get goalBlue =>
      _isDark ? const Color(0xFF32C5FF) : const Color(0xFF0284C7);

  /// Solid amber-orange badge fill for Anomaly Detection.
  static const Color anomalyOrange = Color(0xFFFF7A2F);

  /// Solid royal-blue badge fill for Export Reports.
  static const Color exportBlue = Color(0xFF2563EB);

  /// Ink rendered on top of [primaryLime] fills.
  static Color get onLime =>
      _isDark ? AppColors.onLime : AppColors.lightOnPrimary;

  /// Primary text color (`#F4F6F5` dark / `#111814` light).
  static Color get textPrimary =>
      _isDark ? AppColors.darkOnSurface : AppColors.lightOnSurface;

  /// Muted secondary text color (`#8A8F8B` dark / `#5F6B64` light).
  static Color get textSecondary => _isDark
      ? AppColors.darkOnSurfaceVariant
      : AppColors.lightOnSurfaceVariant;

  /// Subtle tertiary / label / chevron color.
  static Color get textMuted =>
      _isDark ? const Color(0x61FFFFFF) : const Color(0xFF7A8780);

  /// Subtle inset border stroke.
  static Color get borderSubtle =>
      _isDark ? const Color(0x12FFFFFF) : const Color(0xFFE4EAE6);

  /// Subtle stroke for back button / controls.
  static Color get borderControl =>
      _isDark ? const Color(0x14FFFFFF) : AppColors.lightCardBorder;

  /// Hairline inset row divider.
  static Color get dividerHairline =>
      _isDark ? const Color(0x0FFFFFFF) : const Color(0xFFE6ECE8);

  /// Translucent fill for back button / compact controls.
  static Color get controlFill =>
      _isDark ? const Color(0x0FFFFFFF) : AppColors.lightCardSurface;

  /// Translucent fill for summary / switcher pill under hero.
  static Color get pillFill =>
      _isDark ? const Color(0x0CFFFFFF) : const Color(0xFFF6FAF7);

  /// Subtle accent-tinted border for the hero pill.
  static Color get pillLimeBorder =>
      _isDark ? const Color(0x38A3F01A) : const Color(0xFFBAD8C4);

  /// Subtle brand-tinted wash for highlighted bar column.
  static Color get barHighlightWash =>
      _isDark ? const Color(0x1FA3F01A) : const Color(0x1F1E7E3E);

  /// Standard inset container corner radius matching the app's squircle cards.
  static const double insetRadius = 20;

  /// Apple-style continuous-curvature squircle card shape matching
  /// [AppTheme] / [ProfileView] / [AccountsView].
  static ShapeBorder get insetShape => AppShapes.squircle(
    insetRadius,
    side: BorderSide(color: borderControl, width: 1),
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

  /// Soft atmospheric radial top-down green/lime glow fading into [canvas].
  static BoxDecoration get headerGlowDecoration => BoxDecoration(
    gradient: RadialGradient(
      center: const Alignment(0, -1.05),
      radius: 1.15,
      colors: _isDark
          ? const <Color>[
              Color(0x38A3F01A),
              Color(0x17A3F01A),
              Color(0x05A3F01A),
              Color(0x000A0B0A),
            ]
          : const <Color>[
              Color(0x571E7E3E),
              Color(0x2E1E7E3E),
              Color(0x0F1E7E3E),
              Color(0x00FFFFFF),
            ],
      stops: const <double>[0.0, 0.36, 0.66, 1.0],
    ),
  );

  /// Standard inset container decoration matching the active dark/light theme.
  static ShapeDecoration get insetBoxDecoration =>
      ShapeDecoration(color: surface, shape: insetShape);

  /// Sleek translucent pill decoration with a subtle accent border, used for
  /// compact header controls (period badge, Reset, Select All).
  static ShapeDecoration get headerActionPillDecoration => ShapeDecoration(
    color: pillFill,
    shape: StadiumBorder(side: BorderSide(color: pillLimeBorder, width: 1)),
  );

  /// Header title typography.
  static TextStyle get headerTitleStyle => TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: textPrimary,
  );

  /// Uppercase letter-spaced section header typography.
  static TextStyle get sectionHeaderStyle => TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.2,
    color: textMuted,
  );

  /// Muted label rendered directly above the floating hero amount.
  static TextStyle get heroLabelStyle => TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.2,
    color: textSecondary,
  );

  /// Hero currency code (~60% of hero digit size) in the active brand accent.
  static TextStyle get heroCurrencyStyle => TextStyle(
    fontSize: 23,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: primaryLime,
    fontFeatures: tabularFigures,
  );

  /// Hero numeric digits: large, bold, crisp tabular numerals.
  static TextStyle get heroDigitsStyle => TextStyle(
    fontSize: 38,
    fontWeight: FontWeight.w800,
    letterSpacing: -1.1,
    height: 1.08,
    color: textPrimary,
    fontFeatures: tabularFigures,
  );

  /// Primary row title typography.
  static TextStyle get rowTitleStyle =>
      TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: textPrimary);

  /// One-word muted row subtitle typography.
  static TextStyle get rowSubtitleStyle => TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: textSecondary,
  );

  /// Smaller muted currency code on the right side of inset rows.
  static TextStyle get rowCurrencyStyle => TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: textMuted,
    fontFeatures: tabularFigures,
  );

  /// Bold tabular digits on the right side of inset rows.
  static TextStyle get rowDigitsStyle => TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    color: textPrimary,
    fontFeatures: tabularFigures,
  );
}
