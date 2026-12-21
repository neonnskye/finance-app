/// Central configuration constants for the FinPulse Analytics module.
///
/// Keeping default window sizes, fallback codes, and reserved category keys in
/// one place avoids magic literals scattered across calculators, repositories,
/// providers, and views.
abstract final class AnalyticsConstants {
  /// Fallback ISO 4217 currency code used only when no accounts exist in the
  /// database yet.
  static const String defaultFallbackCurrencyCode = 'LKR';

  /// Default number of rolling periods rendered on Analytics trend charts and
  /// report windows (6 weeks, 6 months, or 6 years).
  static const int defaultSeriesLength = 6;

  /// Number of completed historical months shown alongside the next-month
  /// forecast on Expenses Prediction charts and reports.
  static const int predictionHistoryMonths = 5;

  /// Reserved category key for internal account-to-account transfers, which
  /// are excluded from both income and expense analytics.
  static const String transfersCategoryId = 'transfers';

  /// Reserved placeholder category key hidden from category filter pills.
  static const String hiddenCustomCategoryKey = 'custom';

  /// Canonical category key for goal savings contributions.
  static const String goalSavingsCategoryKey = 'goal_savings';
}
