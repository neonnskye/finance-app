/// Single numeric data point plotted on a line or bar chart.
class AnalyticsTimePoint {
  /// Creates an immutable [AnalyticsTimePoint].
  const AnalyticsTimePoint({
    required this.bucketKey,
    required this.label,
    required this.amountMinor,
    this.isHighlighted = false,
    this.baseAmountMinor,
  });

  /// Period bucket key.
  final String bucketKey;

  /// X-axis label (for example, `'May'`, `'Oct'`, or `'W1'`).
  final String label;

  /// Aggregated amount in integer minor units (full bar height when stacked).
  final int amountMinor;

  /// Whether this point should render in its highlighted/active accent style.
  final bool isHighlighted;

  /// Optional lower normal-spend segment (integer minor units) rendered in the
  /// neutral bar color underneath the highlighted unusual segment on stacked
  /// bars (for example, gray normal spend + red unusual cap on Anomaly
  /// Analysis). When `null`, the entire bar renders in a single color.
  final int? baseAmountMinor;

  /// Amount of the highlighted top segment (`amountMinor - baseAmountMinor`)
  /// when stacked, or [amountMinor] when unstacked.
  int get highlightedAmountMinor {
    final int? base = baseAmountMinor;
    if (base == null || base <= 0) {
      return amountMinor;
    }
    return (amountMinor - base).clamp(0, amountMinor);
  }
}

/// Paired income and expense totals for one period bucket on the dashboard chart.
class IncomeExpensePairPoint {
  /// Creates an immutable [IncomeExpensePairPoint].
  const IncomeExpensePairPoint({
    required this.bucketKey,
    required this.label,
    required this.incomeMinor,
    required this.expenseMinor,
    this.isHighlighted = false,
  });

  /// Period bucket key.
  final String bucketKey;

  /// X-axis label.
  final String label;

  /// Total income in integer minor units for this bucket.
  final int incomeMinor;

  /// Total expenses in integer minor units for this bucket.
  final int expenseMinor;

  /// Whether this bar group is highlighted as selected or active.
  final bool isHighlighted;
}

/// Aggregated row representing one income stream or expense category.
class AnalyticsBreakdownItem {
  /// Creates an immutable [AnalyticsBreakdownItem].
  const AnalyticsBreakdownItem({
    required this.id,
    required this.name,
    required this.totalMinor,
    required this.colorValue,
    this.budgetMinor,
  });

  /// Category or stream UUID.
  final String id;

  /// Display name.
  final String name;

  /// Total amount in integer minor units across the active window.
  final int totalMinor;

  /// ARGB32 color value.
  final int colorValue;

  /// Optional budget target in integer minor units (used on Expense Analytics).
  final int? budgetMinor;
}

/// Aggregated KPI totals shown on the Financial Analytics Dashboard.
class AnalyticsDashboardSummary {
  /// Creates an immutable [AnalyticsDashboardSummary].
  const AnalyticsDashboardSummary({
    required this.totalIncomeMinor,
    required this.totalExpenseMinor,
    required this.totalGoalSavingsMinor,
  });

  /// Empty zeroed summary used before data is loaded or when no records exist.
  static const AnalyticsDashboardSummary empty = AnalyticsDashboardSummary(
    totalIncomeMinor: 0,
    totalExpenseMinor: 0,
    totalGoalSavingsMinor: 0,
  );

  /// Total income in integer minor units across the active period window.
  final int totalIncomeMinor;

  /// Total expenses in integer minor units across the active period window.
  final int totalExpenseMinor;

  /// Total goal savings in integer minor units across the active period window.
  final int totalGoalSavingsMinor;
}
