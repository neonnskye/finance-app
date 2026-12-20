import '../data/models/analytics_category_names.dart';
import '../data/models/category_model.dart';
import '../data/models/expense_entry.dart';
import '../data/models/income_entry.dart';

/// Aggregated monetary summary for a single period. All money values are
/// integer cents.
class PeriodSummary {
  /// Creates an immutable [PeriodSummary].
  const PeriodSummary({
    required this.totalIncome,
    required this.totalExpenses,
    required this.totalGoalSavings,
    required this.netSavings,
  });

  /// Zeroed summary returned when no records exist.
  static const PeriodSummary empty = PeriodSummary(
    totalIncome: 0,
    totalExpenses: 0,
    totalGoalSavings: 0,
    netSavings: 0,
  );

  /// Sum of all income entries in cents.
  final int totalIncome;

  /// Sum of all expense entries EXCLUDING `goal_savings`, in cents.
  final int totalExpenses;

  /// Sum of all expense entries with category `goal_savings`, in cents.
  ///
  /// Under FinPulse's zero-based budgeting model, there is no separate "pure
  /// savings" bucket: income is allocated across expenses and goal savings.
  final int totalGoalSavings;

  /// Legacy answer-key field (`totalIncome - totalExpenses`) kept for
  /// compatibility with `expected_results.json`.
  final int netSavings;

  /// Total income allocated to expenses + goal savings (`totalExpenses +
  /// totalGoalSavings`), in integer cents.
  int get totalAllocated => totalExpenses + totalGoalSavings;

  /// Remaining unallocated amount under zero-based budgeting
  /// (`totalIncome - totalExpenses - totalGoalSavings`), in integer cents.
  int get unallocated => totalIncome - totalAllocated;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is PeriodSummary &&
            other.totalIncome == totalIncome &&
            other.totalExpenses == totalExpenses &&
            other.totalGoalSavings == totalGoalSavings &&
            other.netSavings == netSavings);
  }

  @override
  int get hashCode =>
      Object.hash(totalIncome, totalExpenses, totalGoalSavings, netSavings);
}

/// Pure-Dart calculator for period income, expense, goal savings, and net
/// savings totals.
class SummaryCalculator {
  /// Creates a [SummaryCalculator].
  const SummaryCalculator();

  /// Computes a [PeriodSummary] from [income], [expenses], and [categories].
  ///
  /// Rows whose category name is `goal_savings` are counted in
  /// [PeriodSummary.totalGoalSavings] and excluded from
  /// [PeriodSummary.totalExpenses].
  PeriodSummary calculate({
    required List<IncomeEntry> income,
    required List<ExpenseEntry> expenses,
    required List<CategoryModel> categories,
  }) {
    final Set<String> goalSavingsCategoryIds = goalSavingsIdsFrom(categories);

    int totalIncome = 0;
    for (final IncomeEntry entry in income) {
      totalIncome += entry.amount;
    }

    int totalExpenses = 0;
    int totalGoalSavings = 0;
    for (final ExpenseEntry entry in expenses) {
      if (goalSavingsCategoryIds.contains(entry.categoryId)) {
        totalGoalSavings += entry.amount;
      } else {
        totalExpenses += entry.amount;
      }
    }

    return PeriodSummary(
      totalIncome: totalIncome,
      totalExpenses: totalExpenses,
      totalGoalSavings: totalGoalSavings,
      netSavings: totalIncome - totalExpenses,
    );
  }

  /// Extracts the set of category IDs representing `goal_savings`.
  static Set<String> goalSavingsIdsFrom(List<CategoryModel> categories) {
    return {
      for (final CategoryModel category in categories)
        if (AnalyticsCategoryName.isGoalSavingsName(category.name)) category.id,
    };
  }
}
