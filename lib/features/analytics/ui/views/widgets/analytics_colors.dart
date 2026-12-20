import 'package:material_ui/material_ui.dart';

import '../../../../../ui/core/theme/app_theme.dart';

/// Semantic color tokens for the Analytics module aligned with the FinPulse
/// Material 3 dark-lime design system.
abstract final class AnalyticsColors {
  /// Bright electric lime used for income KPIs, charts, and active pills.
  static const Color incomeAccent = AppColors.lime;

  /// Dark-lime tinted card surface for the Income Analytics hero card.
  static const Color incomeHeroSurface = Color(0xFF101A0A);

  /// Vivid coral-red KPI card fill for Expenses on the dashboard.
  static const Color expenseKpiFill = Color(0xFFFF455E);

  /// Vivid coral-red accent used for Expense hero border, line chart, and peak bars.
  static const Color expenseAccent = Color(0xFFFF4D64);

  /// Dark-red tinted card surface for the Expense Analytics hero card.
  static const Color expenseHeroSurface = Color(0xFF1C1013);

  /// Bright amber-orange bar color for standard expense bars on Expense Analytics.
  static const Color expenseBarAmber = Color(0xFFFFA800);

  /// Bright cyan-blue accent used for Goal Savings KPIs, charts, and pills.
  static const Color goalAccent = Color(0xFF32C5FF);

  /// Dark-blue tinted card surface for the Goal Savings Analytics hero card.
  static const Color goalHeroSurface = Color(0xFF0C1824);

  /// Dark text/icon color rendered on top of vibrant lime or sky-blue fills.
  static const Color onVibrantDark = Color(0xFF0D1504);

  /// Highlight pill background behind the active bar group on the dashboard.
  static const Color activeBarHighlight = Color(0xFF223314);

  /// Action banner fill for Expenses Prediction.
  static const Color predictionBannerFill = Color(0xFFFF5A5F);

  /// Action banner fill for Anomaly Detection.
  static const Color anomalyBannerFill = Color(0xFFFF4F4A);

  /// Action banner fill for Export Reports.
  static const Color exportBannerFill = Color(0xFF32C5FF);

  /// Icon tile blue accent used inside the Export Reports banner.
  static const Color exportIconFill = Color(0xFF2563EB);
}
