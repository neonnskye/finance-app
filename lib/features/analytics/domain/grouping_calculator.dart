import '../data/models/analytics_category_names.dart';
import '../data/models/category_model.dart';
import '../data/models/expense_entry.dart';
import '../data/models/income_entry.dart';
import 'period.dart';
import 'summary_calculator.dart';

/// Aggregated totals for one period key (week, month, or year).
class PeriodGroupedSummary {
  /// Creates an immutable [PeriodGroupedSummary].
  const PeriodGroupedSummary({
    required this.periodKey,
    required this.label,
    required this.summary,
    required this.expensesByCategory,
    required this.incomeByMethod,
  });

  /// Canonical period key (`'YYYY-MM-DD'`, `'YYYY-MM'`, or `'YYYY'`).
  final String periodKey;

  /// Short display label (for example, `'Oct'`).
  final String label;

  /// Income, expenses (excluding `goal_savings`), goal savings, and net savings.
  final PeriodSummary summary;

  /// Expense totals keyed by category name (excluding `goal_savings`), in cents.
  final Map<String, int> expensesByCategory;

  /// Income totals keyed by method name, in cents.
  final Map<String, int> incomeByMethod;
}

/// Aggregated expense total for a single category (excluding `goal_savings`).
class CategoryTotal {
  /// Creates an immutable [CategoryTotal].
  const CategoryTotal({
    required this.categoryId,
    required this.categoryName,
    required this.totalAmount,
  });

  final String categoryId;
  final String categoryName;

  /// Total spend in integer cents.
  final int totalAmount;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is CategoryTotal &&
            other.categoryId == categoryId &&
            other.categoryName == categoryName &&
            other.totalAmount == totalAmount);
  }

  @override
  int get hashCode => Object.hash(categoryId, categoryName, totalAmount);
}

/// Aggregated income total for a single income method.
class IncomeMethodTotal {
  /// Creates an immutable [IncomeMethodTotal].
  const IncomeMethodTotal({required this.method, required this.totalAmount});

  final String method;

  /// Total income in integer cents.
  final int totalAmount;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is IncomeMethodTotal &&
            other.method == method &&
            other.totalAmount == totalAmount);
  }

  @override
  int get hashCode => Object.hash(method, totalAmount);
}

/// Pure-Dart calculator for grouping income and expenses by week/month/year,
/// by category, and by income method in Asia/Colombo time (`UTC+05:30`).
class GroupingCalculator {
  /// Creates a [GroupingCalculator].
  const GroupingCalculator({
    this.summaryCalculator = const SummaryCalculator(),
  });

  final SummaryCalculator summaryCalculator;

  /// Groups [income] and [expenses] by [periodType] and returns results sorted
  /// chronologically by period key ascending.
  ///
  /// When [expectedPeriods] is provided, every period in [expectedPeriods] is
  /// guaranteed to appear (with zero totals if empty).
  List<PeriodGroupedSummary> groupByPeriod({
    required PeriodType periodType,
    required List<IncomeEntry> income,
    required List<ExpenseEntry> expenses,
    required List<CategoryModel> categories,
    List<PeriodRange>? expectedPeriods,
  }) {
    final Map<String, List<IncomeEntry>> incomeBuckets = {};
    final Map<String, List<ExpenseEntry>> expenseBuckets = {};
    final Set<String> keys = {};

    if (expectedPeriods != null) {
      for (final PeriodRange range in expectedPeriods) {
        keys.add(range.key);
      }
    }

    for (final IncomeEntry entry in income) {
      final String key = PeriodHelper.keyForUtc(entry.receivedAt, periodType);
      if (expectedPeriods != null && !keys.contains(key)) {
        continue;
      }
      keys.add(key);
      incomeBuckets.putIfAbsent(key, () => <IncomeEntry>[]).add(entry);
    }

    for (final ExpenseEntry entry in expenses) {
      final String key = PeriodHelper.keyForUtc(entry.spentAt, periodType);
      if (expectedPeriods != null && !keys.contains(key)) {
        continue;
      }
      keys.add(key);
      expenseBuckets.putIfAbsent(key, () => <ExpenseEntry>[]).add(entry);
    }

    final List<String> sortedKeys = keys.toList()..sort();
    return sortedKeys
        .map((String key) {
          final List<IncomeEntry> bucketIncome =
              incomeBuckets[key] ?? const <IncomeEntry>[];
          final List<ExpenseEntry> bucketExpenses =
              expenseBuckets[key] ?? const <ExpenseEntry>[];
          final PeriodSummary summary = summaryCalculator.calculate(
            income: bucketIncome,
            expenses: bucketExpenses,
            categories: categories,
          );
          final Map<String, int> byCategory = expensesByCategoryMap(
            expenses: bucketExpenses,
            categories: categories,
          );
          final Map<String, int> byMethod = incomeByMethodMap(
            income: bucketIncome,
          );
          return PeriodGroupedSummary(
            periodKey: key,
            label: PeriodHelper.labelForKey(key, periodType),
            summary: summary,
            expensesByCategory: byCategory,
            incomeByMethod: byMethod,
          );
        })
        .toList(growable: false);
  }

  /// Groups expenses by category (excluding `goal_savings`) sorted descending
  /// by [CategoryTotal.totalAmount].
  List<CategoryTotal> groupExpensesByCategory({
    required List<ExpenseEntry> expenses,
    required List<CategoryModel> categories,
  }) {
    final Map<String, CategoryModel> categoryById = {
      for (final CategoryModel category in categories) category.id: category,
    };
    final Map<String, int> totalsById = {};

    for (final ExpenseEntry entry in expenses) {
      final CategoryModel? category = categoryById[entry.categoryId];
      if (AnalyticsCategoryName.isGoalSavingsName(category?.name)) {
        continue;
      }
      totalsById[entry.categoryId] =
          (totalsById[entry.categoryId] ?? 0) + entry.amount;
    }

    final List<CategoryTotal> results = totalsById.entries
        .map(
          (MapEntry<String, int> entry) => CategoryTotal(
            categoryId: entry.key,
            categoryName: categoryById[entry.key]?.name ?? 'unknown',
            totalAmount: entry.value,
          ),
        )
        .toList();

    results.sort((CategoryTotal a, CategoryTotal b) {
      final int cmp = b.totalAmount.compareTo(a.totalAmount);
      return cmp != 0 ? cmp : a.categoryName.compareTo(b.categoryName);
    });
    return List.unmodifiable(results);
  }

  /// Returns a map of `categoryName -> totalAmount` in cents, excluding
  /// `goal_savings`.
  Map<String, int> expensesByCategoryMap({
    required List<ExpenseEntry> expenses,
    required List<CategoryModel> categories,
  }) {
    final List<CategoryTotal> items = groupExpensesByCategory(
      expenses: expenses,
      categories: categories,
    );
    return Map<String, int>.unmodifiable({
      for (final CategoryTotal item in items)
        item.categoryName: item.totalAmount,
    });
  }

  /// Groups income entries by method sorted descending by
  /// [IncomeMethodTotal.totalAmount].
  List<IncomeMethodTotal> groupIncomeByMethod({
    required List<IncomeEntry> income,
  }) {
    final Map<String, int> totals = {};
    for (final IncomeEntry entry in income) {
      totals[entry.method] = (totals[entry.method] ?? 0) + entry.amount;
    }

    final List<IncomeMethodTotal> results = totals.entries
        .map(
          (MapEntry<String, int> entry) =>
              IncomeMethodTotal(method: entry.key, totalAmount: entry.value),
        )
        .toList();

    results.sort((IncomeMethodTotal a, IncomeMethodTotal b) {
      final int cmp = b.totalAmount.compareTo(a.totalAmount);
      return cmp != 0 ? cmp : a.method.compareTo(b.method);
    });
    return List.unmodifiable(results);
  }

  /// Returns a map of `method -> totalAmount` in cents.
  Map<String, int> incomeByMethodMap({required List<IncomeEntry> income}) {
    final List<IncomeMethodTotal> items = groupIncomeByMethod(income: income);
    return Map<String, int>.unmodifiable({
      for (final IncomeMethodTotal item in items) item.method: item.totalAmount,
    });
  }
}
