/// Canonical category names used in Analytics mock JSON and calculators.
///
/// Treat [goalSavings] as goal savings contributions, NOT as an expense.
enum AnalyticsCategoryName {
  custom(key: 'custom', displayLabel: 'Custom'),
  utilities(key: 'utilities', displayLabel: 'Utilities'),
  food(key: 'food', displayLabel: 'Food'),
  transportation(key: 'transportation', displayLabel: 'Transportation'),
  grocery(key: 'grocery', displayLabel: 'Grocery'),
  goalSavings(key: 'goal_savings', displayLabel: 'Goal Savings');

  const AnalyticsCategoryName({required this.key, required this.displayLabel});

  /// Raw category name stored in JSON / database.
  final String key;

  /// Human-readable label for display.
  final String displayLabel;

  /// Whether this category represents goal savings rather than an expense.
  bool get isGoalSavings => this == AnalyticsCategoryName.goalSavings;

  /// Looks up an [AnalyticsCategoryName] from a raw [name], or `null`.
  static AnalyticsCategoryName? tryParse(String name) {
    final String normalized = name.trim().toLowerCase();
    for (final AnalyticsCategoryName value in AnalyticsCategoryName.values) {
      if (value.key == normalized) {
        return value;
      }
    }
    return null;
  }

  /// Returns `true` when [name] represents goal savings (`goal_savings` or
  /// `savings`).
  static bool isGoalSavingsName(String? name) {
    if (name == null) {
      return false;
    }
    final String normalized = name.trim().toLowerCase();
    return normalized == AnalyticsCategoryName.goalSavings.key ||
        normalized == 'savings';
  }
}
