import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Spacing scale on the Material 3 4dp baseline grid.
///
/// Flutter's Material library does not expose spacing design tokens, so the app
/// keeps one named scale here instead of scattering literals across screens.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

/// Sizes reused across screens.
abstract final class AppSizes {
  /// Minimum tappable height, per Material guidance.
  static const double tapTarget = kMinInteractiveDimension;

  /// Height of the add-account tile (two tap targets).
  static const double addAccountTile = tapTarget * 2;
}

/// Apple-style squircle (continuous curvature) shape helpers.
abstract final class AppShapes {
  /// Multiplier converting a standard corner radius into an equivalent
  /// [ContinuousRectangleBorder] radius.
  static const double _squircleFactor = 2.0;

  static ContinuousRectangleBorder squircle(
    double radius, {
    BorderSide side = BorderSide.none,
  }) {
    return ContinuousRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(radius * _squircleFactor)),
      side: side,
    );
  }

  static ContinuousRectangleBorder topSquircle(double radius) {
    return ContinuousRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(radius * _squircleFactor),
      ),
    );
  }
}

/// Brand color palette derived from the app's dark lime design system.
abstract final class AppColors {
  static const Color lime = Color(0xFFA3F01A);
  static const Color onLime = Color(0xFF0A0B0A);
  static const Color heroTileSurface = Color(0xFF0E1508);
  static const Color skyBlue = Color(0xFF38BDF8);
  static const Color onSkyBlue = Color(0xFF061B26);

  static const Color darkBackground = Color(0xFF0A0B0A);
  static const Color darkCardSurface = Color(0xFF151716);
  static const Color darkSurfaceElevated = Color(0xFF1E211F);
  static const Color darkCardBorder = Color(0xFF262A27);
  static const Color darkChipSurface = Color(0xFF1B260F);
  static const Color darkOnSurface = Color(0xFFF4F6F5);
  static const Color darkOnSurfaceVariant = Color(0xFF8A8F8B);
  static const Color darkError = Color(0xFFFF6B6B);

  static const Color darkGreen = Color(0xFF15803D);
  static const Color onDarkGreen = Color(0xFFFFFFFF);
  static const Color lightBackground = Color(0xFFFFFFFF);
  static const Color lightCardSurface = Color(0xFFF5F6F8);
  static const Color lightSurfaceElevated = Color(0xFFEBEEF2);
  static const Color lightCardBorder = Color(0xFFE2E5EA);
  static const Color lightHeroTileSurface = Color(0xFFECFDF3);
  static const Color lightChipSurface = Color(0xFFD1FAE5);
  static const Color lightOnSurface = Color(0xFF111315);
  static const Color lightOnSurfaceVariant = Color(0xFF646A73);
  static const Color lightError = Color(0xFFDC2626);
}

/// The app's Material 3 theme, derived from a [ColorScheme].
///
/// Every screen reads its colors from [Theme]. Typography, card, and chip
/// styling live here too, keeping screens consistent.
ThemeData buildAppTheme({required ColorScheme colorScheme}) {
  final bool isDark = colorScheme.brightness == Brightness.dark;
  final TextTheme base = GoogleFonts.interTextTheme(
    ThemeData(
      colorScheme: colorScheme,
      brightness: colorScheme.brightness,
    ).textTheme,
  );

  final TextTheme textTheme = base.copyWith(
    displaySmall: base.displaySmall?.copyWith(fontWeight: FontWeight.w800),
    headlineLarge: base.headlineLarge?.copyWith(fontWeight: FontWeight.w700),
    titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );

  return ThemeData(
    colorScheme: colorScheme,
    brightness: colorScheme.brightness,
    scaffoldBackgroundColor: colorScheme.surface,
    fontFamily: GoogleFonts.inter().fontFamily,
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: colorScheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: textTheme.titleMedium?.copyWith(
        color: colorScheme.onSurface,
        fontWeight: FontWeight.w700,
        fontSize: 18,
      ),
    ),
    cardTheme: CardThemeData(
      color: isDark
          ? colorScheme.surfaceContainerHigh
          : colorScheme.surfaceContainerLow,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: AppShapes.squircle(
        20,
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : colorScheme.outlineVariant,
        ),
      ),
    ),
    dialogTheme: DialogThemeData(shape: AppShapes.squircle(AppSpacing.lg)),
    chipTheme: ChipThemeData(
      backgroundColor: colorScheme.secondaryContainer,
      side: BorderSide.none,
      shape: AppShapes.squircle(AppSpacing.sm),
      labelStyle: textTheme.labelSmall?.copyWith(
        color: colorScheme.onSecondaryContainer,
        fontWeight: FontWeight.w600,
      ),
      labelPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
    ),
  );
}

/// App color scheme for the given [brightness].
ColorScheme fallbackColorScheme({required Brightness brightness}) {
  if (brightness == Brightness.dark) {
    return const ColorScheme(
      brightness: Brightness.dark,
      primary: AppColors.lime,
      onPrimary: AppColors.onLime,
      primaryContainer: AppColors.heroTileSurface,
      onPrimaryContainer: AppColors.lime,
      secondary: AppColors.skyBlue,
      onSecondary: AppColors.onSkyBlue,
      secondaryContainer: AppColors.darkChipSurface,
      onSecondaryContainer: AppColors.lime,
      error: AppColors.darkError,
      onError: Color(0xFF2B0707),
      surface: AppColors.darkBackground,
      onSurface: AppColors.darkOnSurface,
      onSurfaceVariant: AppColors.darkOnSurfaceVariant,
      surfaceContainerLow: AppColors.darkBackground,
      surfaceContainerHigh: AppColors.darkCardSurface,
      surfaceContainerHighest: AppColors.darkSurfaceElevated,
      outline: AppColors.darkCardBorder,
      outlineVariant: AppColors.darkCardBorder,
    );
  }
  return const ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.darkGreen,
    onPrimary: AppColors.onDarkGreen,
    primaryContainer: AppColors.lightHeroTileSurface,
    onPrimaryContainer: AppColors.darkGreen,
    secondary: AppColors.skyBlue,
    onSecondary: AppColors.onSkyBlue,
    secondaryContainer: AppColors.lightChipSurface,
    onSecondaryContainer: AppColors.darkGreen,
    error: AppColors.lightError,
    onError: Color(0xFFFFFFFF),
    surface: AppColors.lightBackground,
    onSurface: AppColors.lightOnSurface,
    onSurfaceVariant: AppColors.lightOnSurfaceVariant,
    surfaceContainerLow: AppColors.lightBackground,
    surfaceContainerHigh: AppColors.lightCardSurface,
    surfaceContainerHighest: AppColors.lightSurfaceElevated,
    outline: AppColors.lightCardBorder,
    outlineVariant: AppColors.lightCardBorder,
  );
}
