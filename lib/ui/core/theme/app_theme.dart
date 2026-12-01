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

/// The app's Material 3 theme, derived from a [ColorScheme].
///
/// Colors come from [colorScheme] — the OS wallpaper palette under Material You,
/// or a seed-generated scheme as a fallback — so every screen reads its colors
/// from [Theme]. Typography, card, and chip styling live here too, keeping
/// screens consistent.
ThemeData buildAppTheme({required ColorScheme colorScheme}) {
  final bool isDark = colorScheme.brightness == Brightness.dark;
  final TextTheme base = ThemeData(
    colorScheme: colorScheme,
    brightness: colorScheme.brightness,
  ).textTheme;

  final TextTheme textTheme = base.copyWith(
    headlineLarge: base.headlineLarge?.copyWith(fontWeight: FontWeight.w700),
    titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );

  return ThemeData(
    colorScheme: colorScheme,
    brightness: colorScheme.brightness,
    textTheme: textTheme,
    cardTheme: CardThemeData(
      color: isDark
          ? colorScheme.surfaceContainerHigh
          : colorScheme.surfaceContainerLow,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colorScheme.secondaryContainer,
      side: BorderSide.none,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppSpacing.sm)),
      ),
      labelStyle: textTheme.labelSmall?.copyWith(
        color: colorScheme.onSecondaryContainer,
      ),
      labelPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
    ),
  );
}

/// Fallback scheme used when the platform does not provide dynamic colors.
ColorScheme fallbackColorScheme({required Brightness brightness}) {
  return ColorScheme.fromSeed(seedColor: Colors.teal, brightness: brightness);
}
