/// Time granularity supported across the FinPulse analytics screens.
enum AnalyticsPeriod {
  weekly(label: 'Weekly', unitLabel: 'Weekly'),
  monthly(label: 'Monthly', unitLabel: 'Monthly'),
  yearly(label: 'Yearly', unitLabel: 'Yearly');

  const AnalyticsPeriod({required this.label, required this.unitLabel});

  /// Display label used in tabs and period badges.
  final String label;

  /// Unit adjective used in card subtitles (for example, `'Monthly Spend'`).
  final String unitLabel;
}

/// One local-time aggregation bucket (a single week, month, or year).
class AnalyticsPeriodBucket {
  /// Creates an immutable [AnalyticsPeriodBucket].
  const AnalyticsPeriodBucket({
    required this.key,
    required this.label,
    required this.startLocal,
    required this.endLocal,
    this.isCurrent = false,
  });

  /// Stable bucket identifier (for example, `'2026-10'`, `'W-2026-10-05'`, or `'2026'`).
  final String key;

  /// Short axis label displayed beneath charts (for example, `'Oct'`).
  final String label;

  /// Inclusive local start of the bucket.
  final DateTime startLocal;

  /// Inclusive local end of the bucket.
  final DateTime endLocal;

  /// Whether this bucket represents the active/latest period in the window.
  final bool isCurrent;

  /// Inclusive UTC epoch milliseconds for querying data sources.
  int get startUtcMs => startLocal.toUtc().millisecondsSinceEpoch;

  /// Inclusive UTC epoch milliseconds for querying data sources.
  int get endUtcMs => endLocal.toUtc().millisecondsSinceEpoch;
}
