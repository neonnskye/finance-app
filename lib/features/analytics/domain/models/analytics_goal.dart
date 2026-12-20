/// Read-only savings goal DTO consumed by Goal Savings Analytics.
class AnalyticsGoal {
  /// Creates an immutable [AnalyticsGoal].
  const AnalyticsGoal({
    required this.id,
    required this.name,
    required this.targetMinor,
    required this.currentMinor,
    required this.currencyCode,
    required this.colorValue,
    this.targetDateUtcMs,
  });

  /// Goal UUID.
  final String id;

  /// Display title of the savings goal.
  final String name;

  /// Target savings amount in integer minor units.
  final int targetMinor;

  /// Current saved amount in integer minor units.
  final int currentMinor;

  /// ISO 4217 currency code (for example, `'LKR'`).
  final String currencyCode;

  /// ARGB32 color value used in pills and goal rows.
  final int colorValue;

  /// Optional target completion date in UTC epoch milliseconds.
  final int? targetDateUtcMs;

  /// Completion progress clamped to `0.0..1.0`.
  double get progressRatio {
    if (targetMinor <= 0) {
      return 0.0;
    }
    return (currentMinor / targetMinor).clamp(0.0, 1.0);
  }
}

/// Read-only goal contribution DTO consumed by Goal Savings Analytics.
class AnalyticsGoalContribution {
  /// Creates an immutable [AnalyticsGoalContribution].
  const AnalyticsGoalContribution({
    required this.id,
    required this.goalId,
    required this.amountMinor,
    required this.currencyCode,
    required this.contributedAtUtcMs,
  });

  /// Contribution UUID.
  final String id;

  /// Parent savings goal UUID.
  final String goalId;

  /// Contribution amount in integer minor units.
  final int amountMinor;

  /// ISO 4217 currency code.
  final String currencyCode;

  /// UTC epoch milliseconds when the contribution was made.
  final int contributedAtUtcMs;
}
