import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  static const background = Color(0xFF0E1418);
  static const surface = Color(0xFF1A2229);
  static const surfaceMuted = Color(0xFF2B3742);
  static const outline = Color(0xFF2E3A44);
  static const textPrimary = Color(0xFFF4F7FA);
  static const textSecondary = Color(0xFF8B98A5);
  static const positive = Color(0xFF4ADE80);
  static const negative = Color(0xFFF87171);
  static const accent = Color(0xFF22B8CF);
}

ThemeData buildAppTheme() {
  final ColorScheme colorScheme = ColorScheme.fromSeed(
    seedColor: AppColors.accent,
    brightness: .dark,
  ).copyWith(surface: AppColors.surface);

  return ThemeData(
    useMaterial3: true,
    brightness: .dark,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: AppColors.background,
    splashFactory: InkSparkle.splashFactory,
  );
}
